-- Align every course/document/storage entitlement with the verified hybrid-payment rules.
-- Fixed business thresholds: 10,000 XOF partial; 20,000 XOF full.
begin;

create or replace function private.candidate_access_level_for_formation(p_formation text)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_user uuid := auth.uid();
  v_level integer := 0;
begin
  if v_user is null or p_formation is null then return 'none'; end if;
  if not private.has_profile_role(v_user, 'candidate') then return 'none'; end if;
  if not exists(select 1 from public.profiles pr where pr.id=v_user and pr.access_mode='active') then
    return 'none';
  end if;

  select coalesce(max(
    case
      when coalesce(paid.total_paid,0) >= 20000 then 2
      when coalesce(paid.total_paid,0) >= 10000 then 1
      else 0
    end
  ),0)
  into v_level
  from public.inscriptions i
  left join lateral (
    select sum(p.amount) as total_paid
    from public.payments p
    where p.inscription_id=i.id
      and p.user_id=v_user
      and p.payment_type in ('tuition','scolarite')
      and p.status='confirmed'
      and p.verified_at is not null
  ) paid on true
  where i.user_id=v_user
    and i.status='approved'
    and lower(btrim(i.formation))=lower(btrim(p_formation))
    and coalesce(i.tuition_due,0)>0
    and (
      coalesce(i.registration_fee,0)=0
      or exists(
        select 1 from public.payments rp
        where rp.inscription_id=i.id
          and rp.user_id=v_user
          and rp.payment_type='inscription'
          and rp.status='confirmed'
          and rp.verified_at is not null
      )
    );

  return case when v_level>=2 then 'full' when v_level=1 then 'partial' else 'none' end;
end;
$function$;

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
    join public.inscriptions i on i.user_id=pr.id and i.status='approved'
    where pr.id=(select auth.uid())
      and pr.role='candidate'
      and pr.access_mode='active'
      and (
        coalesce(i.registration_fee,0)=0
        or exists(
          select 1 from public.payments rp
          where rp.inscription_id=i.id
            and rp.user_id=pr.id
            and rp.payment_type='inscription'
            and rp.status='confirmed'
            and rp.verified_at is not null
        )
      )
      and case lower(coalesce(p_access_level,''))
        when 'free' then true
        when 'partial' then exists(
          select 1 from public.payments p
          where p.inscription_id=i.id and p.user_id=pr.id
            and p.payment_type in ('tuition','scolarite')
            and p.status='confirmed' and p.verified_at is not null
          group by p.user_id having sum(p.amount)>=10000
        )
        when 'full' then exists(
          select 1 from public.payments p
          where p.inscription_id=i.id and p.user_id=pr.id
            and p.payment_type in ('tuition','scolarite')
            and p.status='confirmed' and p.verified_at is not null
          group by p.user_id having sum(p.amount)>=20000
        )
        else false
      end
  );
$function$;

create or replace function private.candidate_can_access_document(p_document_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.documents d
    join public.profiles pr on pr.id=(select auth.uid())
    where d.id=p_document_id
      and pr.role='candidate'
      and pr.access_mode='active'
      and (
        (
          d.is_premium is true
          and exists(
            select 1 from public.premium_access pa
            where pa.user_id=pr.id and pa.document_id=d.id
              and pa.active and (pa.expires_at is null or pa.expires_at>now())
          )
        )
        or
        (
          d.is_premium is false
          and (
            (
              d.course_id is not null
              and exists(
                select 1
                from public.courses c
                where c.id=d.course_id
                  and c.is_published
                  and c.formation is not null
                  and exists(
                    select 1 from public.inscriptions i
                    where i.user_id=pr.id and i.status='approved'
                      and lower(btrim(i.formation))=lower(btrim(c.formation))
                      and (
                        coalesce(i.registration_fee,0)=0
                        or exists(
                          select 1 from public.payments rp
                          where rp.inscription_id=i.id and rp.user_id=pr.id
                            and rp.payment_type='inscription'
                            and rp.status='confirmed' and rp.verified_at is not null
                        )
                      )
                  )
                  and case lower(coalesce(d.access_level,''))
                    when 'free' then true
                    when 'partial' then private.candidate_access_level_for_formation(c.formation) in ('partial','full')
                    when 'full' then private.candidate_access_level_for_formation(c.formation)='full'
                    else false
                  end
              )
            )
            or
            (
              d.course_id is null
              and d.access_level='free'
              and exists(
                select 1 from public.inscriptions i
                where i.user_id=pr.id and i.status='approved'
                  and (
                    coalesce(i.registration_fee,0)=0
                    or exists(
                      select 1 from public.payments rp
                      where rp.inscription_id=i.id and rp.user_id=pr.id
                        and rp.payment_type='inscription'
                        and rp.status='confirmed' and rp.verified_at is not null
                    )
                  )
              )
            )
          )
        )
      )
  );
$function$;

drop policy if exists documents_read_entitled_admin on public.documents;
drop policy if exists documents_select_by_access on public.documents;
create policy documents_select_entitled
on public.documents for select to authenticated
using (private.is_admin() or private.candidate_can_access_document(id));

drop policy if exists documents_storage_read_entitled on storage.objects;
create policy documents_storage_read_entitled
on storage.objects for select to authenticated
using (
  bucket_id in ('ls-ressources','ls-premium','premium-documents')
  and (
    private.is_admin()
    or exists(
      select 1 from public.documents d
      where d.storage_path=objects.name
        and private.candidate_can_access_document(d.id)
        and (
          (bucket_id in ('ls-ressources','premium-documents') and d.is_premium is false)
          or
          (bucket_id in ('ls-premium','premium-documents') and d.is_premium is true)
        )
    )
  )
);

commit;