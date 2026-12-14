-- Count only manually verified tuition payments for each access tier.
-- This deliberately excludes confirmed legacy rows without verified_at.
create or replace function private.candidate_can_access_content_level(p_access_level text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.profiles pr
    where pr.id = (select auth.uid())
      and pr.role = 'candidate'
      and pr.access_mode = 'active'
      and case lower(coalesce(p_access_level, ''))
        when 'free' then true
        when 'partial' then
          exists (
            select 1 from public.inscriptions i
            where i.user_id = pr.id and i.status = 'approved'
          )
          and exists (
            select 1
            from public.payments p
            where p.user_id = pr.id
              and p.payment_type = 'tuition'
              and p.status = 'confirmed'
              and p.verified_at is not null
            group by p.user_id
            having sum(p.amount) >= 10000
          )
        when 'full' then
          exists (
            select 1 from public.inscriptions i
            where i.user_id = pr.id and i.status = 'approved'
          )
          and exists (
            select 1
            from public.payments p
            where p.user_id = pr.id
              and p.payment_type = 'tuition'
              and p.status = 'confirmed'
              and p.verified_at is not null
            group by p.user_id
            having sum(p.amount) >= 20000
          )
        else false
      end
  );
$function$;

revoke all on function private.candidate_can_access_content_level(text) from public, anon;
grant execute on function private.candidate_can_access_content_level(text) to authenticated;
