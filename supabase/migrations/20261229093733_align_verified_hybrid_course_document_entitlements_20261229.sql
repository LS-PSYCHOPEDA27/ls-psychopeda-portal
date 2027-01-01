begin;

create or replace function private.get_tuition_snapshot(p_user_id uuid)
returns table(confirmed_tuition_total numeric,threshold_reached_at timestamptz,balance_due_at timestamptz)
language sql stable security definer set search_path=''
as $function$
  with ordered_payments as (
    select p.inscription_id,p.verified_at,
      sum(p.amount::numeric) over(partition by p.inscription_id order by p.verified_at,p.id rows between unbounded preceding and current row) running_total
    from public.payments p
    join public.inscriptions i on i.id=p.inscription_id and i.user_id=p_user_id and i.status='approved'
    where p.user_id=p_user_id and p.payment_type='tuition' and p.status='confirmed' and p.verified_at is not null
  ),
  threshold as (select min(verified_at) reached_at from ordered_payments where running_total>=10000),
  total as (
    select coalesce(sum(p.amount::numeric),0)::numeric amount
    from public.payments p
    join public.inscriptions i on i.id=p.inscription_id and i.user_id=p_user_id and i.status='approved'
    where p.user_id=p_user_id and p.payment_type='tuition' and p.status='confirmed' and p.verified_at is not null
  )
  select total.amount,threshold.reached_at,
    case when threshold.reached_at is null then null
      else (date_trunc('month',threshold.reached_at)+interval '2 months'-interval '1 day')::timestamptz end
  from total cross join threshold;
$function$;

create or replace function private.candidate_can_access_content_level(p_access_level text)
returns boolean language sql stable security definer set search_path=''
as $function$
  select exists (
    select 1 from public.profiles pr
    where pr.id=(select auth.uid()) and pr.role='candidate' and pr.access_mode='active'
      and case lower(coalesce(p_access_level,''))
        when 'free' then true
        when 'partial' then exists (
          select 1 from public.inscriptions i
          where i.user_id=pr.id and i.status='approved'
            and (coalesce(i.registration_fee,0)=0 or exists (
              select 1 from public.payments rp where rp.inscription_id=i.id and rp.user_id=pr.id
                and rp.payment_type='inscription' and rp.status='confirmed' and rp.verified_at is not null))
            and exists (
              select 1 from public.payments p where p.inscription_id=i.id and p.user_id=pr.id
                and p.payment_type='tuition' and p.status='confirmed' and p.verified_at is not null
              group by p.inscription_id having sum(p.amount)>=10000))
        when 'full' then exists (
          select 1 from public.inscriptions i
          where i.user_id=pr.id and i.status='approved'
            and (coalesce(i.registration_fee,0)=0 or exists (
              select 1 from public.payments rp where rp.inscription_id=i.id and rp.user_id=pr.id
                and rp.payment_type='inscription' and rp.status='confirmed' and rp.verified_at is not null))
            and exists (
              select 1 from public.payments p where p.inscription_id=i.id and p.user_id=pr.id
                and p.payment_type='tuition' and p.status='confirmed' and p.verified_at is not null
              group by p.inscription_id having sum(p.amount)>=20000))
        else false
      end
  );
$function$;

create or replace function private.candidate_can_access_paid_courses()
returns boolean language sql stable security definer set search_path=''
as $function$
  select exists (
    select 1 from public.profiles pr
    join public.inscriptions i on i.user_id=pr.id and i.status='approved'
    where pr.id=(select auth.uid()) and pr.role='candidate' and pr.access_mode='active'
      and (coalesce(i.registration_fee,0)=0 or exists (
        select 1 from public.payments rp where rp.inscription_id=i.id and rp.user_id=pr.id
          and rp.payment_type='inscription' and rp.status='confirmed' and rp.verified_at is not null))
      and exists (
        select 1 from public.payments p where p.inscription_id=i.id and p.user_id=pr.id
          and p.payment_type='tuition' and p.status='confirmed' and p.verified_at is not null
        group by p.inscription_id having sum(p.amount)>=10000)
  );
$function$;

create or replace function private.candidate_can_access_document(p_document_id uuid)
returns boolean language sql stable security definer set search_path=''
as $function$
  select exists (
    select 1 from public.documents d
    join public.profiles pr on pr.id=(select auth.uid())
    where d.id=p_document_id and pr.role='candidate' and pr.access_mode='active'
      and (
        (d.is_premium is true and exists (
          select 1 from public.premium_access pa where pa.user_id=pr.id and pa.document_id=d.id
            and pa.active and (pa.expires_at is null or pa.expires_at>now())))
        or
        (d.is_premium is false and d.course_id is not null and exists (
          select 1 from public.courses c
          join public.inscriptions i on i.user_id=pr.id and i.status='approved'
            and lower(btrim(i.formation))=lower(btrim(c.formation))
          where c.id=d.course_id and c.is_published and c.formation is not null
            and (coalesce(i.registration_fee,0)=0 or exists (
              select 1 from public.payments rp where rp.inscription_id=i.id and rp.user_id=pr.id
                and rp.payment_type='inscription' and rp.status='confirmed' and rp.verified_at is not null))
            and case lower(coalesce(d.access_level,''))
              when 'free' then true
              when 'partial' then exists (
                select 1 from public.payments p where p.inscription_id=i.id and p.user_id=pr.id
                  and p.payment_type='tuition' and p.status='confirmed' and p.verified_at is not null
                group by p.inscription_id having sum(p.amount)>=10000)
              when 'full' then exists (
                select 1 from public.payments p where p.inscription_id=i.id and p.user_id=pr.id
                  and p.payment_type='tuition' and p.status='confirmed' and p.verified_at is not null
                group by p.inscription_id having sum(p.amount)>=20000)
              else false end))
        or
        (d.is_premium is false and d.course_id is null and lower(coalesce(d.access_level,''))='free'
          and exists (
            select 1 from public.inscriptions i where i.user_id=pr.id and i.status='approved'
              and (coalesce(i.registration_fee,0)=0 or exists (
                select 1 from public.payments rp where rp.inscription_id=i.id and rp.user_id=pr.id
                  and rp.payment_type='inscription' and rp.status='confirmed' and rp.verified_at is not null))))
      )
  );
$function$;

grant usage on schema private to authenticated,service_role;
revoke all on function private.get_tuition_snapshot(uuid) from public,anon,authenticated;
grant execute on function private.get_tuition_snapshot(uuid) to service_role;
revoke all on function private.candidate_can_access_content_level(text) from public,anon;
grant execute on function private.candidate_can_access_content_level(text) to authenticated,service_role;
revoke all on function private.candidate_can_access_paid_courses() from public,anon;
grant execute on function private.candidate_can_access_paid_courses() to authenticated,service_role;
revoke all on function private.candidate_can_access_document(uuid) from public,anon;
grant execute on function private.candidate_can_access_document(uuid) to authenticated,service_role;

drop policy if exists documents_read_entitled_admin on public.documents;
create policy documents_read_entitled_admin on public.documents for select to authenticated
using ((select private.is_admin()) or (select private.candidate_can_access_document(documents.id)));
drop policy if exists ls_premium_read_authorized on storage.objects;
drop policy if exists documents_storage_read_entitled on storage.objects;
create policy documents_storage_read_entitled on storage.objects for select to authenticated
using (bucket_id in ('ls-ressources','ls-premium') and (
  (select private.is_admin()) or exists (
    select 1 from public.documents d where d.storage_path=objects.name
      and private.candidate_can_access_document(d.id)
  )
));
commit;