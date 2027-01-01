-- LS-PSYCHOPEDA: production compatibility alignment after 20261227250000.
-- Forward-only. Preserves existing rows; does not seed candidates, payments, or content.
-- Supports legacy profiles.role and optional profiles.roles without static column references.
begin;

create or replace function private.has_profile_role(p_user_id uuid, p_role text)
returns boolean language sql stable security definer set search_path = ''
as $function$
  select exists (
    select 1 from public.profiles p
    where p.id = p_user_id
      and (p.role = p_role or coalesce(to_jsonb(p)->'roles','[]'::jsonb) ? p_role)
  );
$function$;
revoke all on function private.has_profile_role(uuid,text) from public,anon,authenticated;

create or replace function private.is_admin()
returns boolean language sql stable security definer set search_path = ''
as $function$ select private.has_profile_role((select auth.uid()),'admin'); $function$;
create or replace function private.is_finance_agent()
returns boolean language sql stable security definer set search_path = ''
as $function$
 select private.has_profile_role((select auth.uid()),'finance_agent')
     or private.has_profile_role((select auth.uid()),'admin');
$function$;

-- Patch the internal verifier only when its expected source fragment is present.
do $migration$
declare v_definition text;
 v_old text := $old$
  select pr.role into v_role from public.profiles pr where pr.id=v_actor;
  if v_role is null or v_role not in ('admin','finance_agent') then
    raise exception 'admin_role_required' using errcode='42501';
  end if;
$old$;
 v_new text := $new$
  if not (private.has_profile_role(v_actor,'admin')
       or private.has_profile_role(v_actor,'finance_agent')) then
    raise exception 'admin_role_required' using errcode='42501';
  end if;
$new$;
begin
 if to_regprocedure('private.admin_verify_payment_internal(uuid,text,text,uuid)') is null then
   raise exception 'Required internal payment verifier is missing; apply migrations through 20261227150000 first';
 end if;
 select pg_get_functiondef('private.admin_verify_payment_internal(uuid,text,text,uuid)'::regprocedure) into v_definition;
 if position(v_old in v_definition)>0 then
   execute replace(v_definition,v_old,v_new);
 elsif position('private.has_profile_role(v_actor' in v_definition)=0 then
   raise exception 'payment_internal_source_drift: manual review required';
 end if;
end;
$migration$;

-- Rebuild the public wrapper while preserving its existing return type and service-only grant.
do $wrapper$
declare v_return_type text;
begin
 select pg_get_function_result(p.oid) into v_return_type
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.proname='admin_verify_payment'
   and pg_get_function_identity_arguments(p.oid)='p_payment_id uuid, p_decision text, p_reason text, p_admin_id uuid'
 limit 1;
 if v_return_type is null then raise exception 'public.admin_verify_payment signature not found'; end if;
 drop function public.admin_verify_payment(uuid,text,text,uuid);
 if v_return_type='boolean' then
  execute $ddl$
   create function public.admin_verify_payment(p_payment_id uuid,p_decision text,p_reason text,p_admin_id uuid)
   returns boolean language plpgsql security definer set search_path=''
   as $body$
   begin
    if p_admin_id is null or not (private.has_profile_role(p_admin_id,'admin') or private.has_profile_role(p_admin_id,'finance_agent')) then
      raise exception 'admin_role_required' using errcode='42501';
    end if;
    perform set_config('request.jwt.claim.sub',p_admin_id::text,true);
    return coalesce((private.admin_verify_payment_internal(p_payment_id,p_decision,p_reason,p_admin_id)->>'ok')::boolean,false);
   end;
   $body$
  $ddl$;
 else
  execute $ddl$
   create function public.admin_verify_payment(p_payment_id uuid,p_decision text,p_reason text,p_admin_id uuid)
   returns jsonb language plpgsql security definer set search_path=''
   as $body$
   begin
    if p_admin_id is null or not (private.has_profile_role(p_admin_id,'admin') or private.has_profile_role(p_admin_id,'finance_agent')) then
      raise exception 'admin_role_required' using errcode='42501';
    end if;
    perform set_config('request.jwt.claim.sub',p_admin_id::text,true);
    return private.admin_verify_payment_internal(p_payment_id,p_decision,p_reason,p_admin_id);
   end;
   $body$
  $ddl$;
 end if;
end;
$wrapper$;
revoke all on function public.admin_verify_payment(uuid,text,text,uuid) from public,anon,authenticated;
grant execute on function public.admin_verify_payment(uuid,text,text,uuid) to service_role;
revoke all on function private.admin_verify_payment_internal(uuid,text,text,uuid) from public,anon,authenticated;
grant execute on function private.admin_verify_payment_internal(uuid,text,text,uuid) to service_role;

-- Count only verified tuition payments bound to the same candidate's approved inscription.
create or replace function private.get_tuition_snapshot(p_user_id uuid)
returns table(confirmed_tuition_total numeric,threshold_reached_at timestamptz,balance_due_at timestamptz)
language sql stable security definer set search_path=''
as $function$
 with ordered_payments as (
  select p.verified_at,
   sum(p.amount::numeric) over(order by p.verified_at,p.id rows between unbounded preceding and current row) running_total
  from public.payments p
  join public.inscriptions i on i.id=p.inscription_id and i.user_id=p_user_id and i.status='approved'
  where p.user_id=p_user_id and p.payment_type='tuition' and p.status='confirmed' and p.verified_at is not null
 ), threshold as (
  select min(verified_at) reached_at from ordered_payments where running_total>=10000
 ), total as (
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

-- Align candidate content checks with the same role helper and verified-payment rule.
create or replace function private.candidate_can_access_content_level(p_access_level text)
returns boolean language sql stable security definer set search_path=''
as $function$
 select exists(
  select 1 from public.profiles pr
  join public.inscriptions i on i.user_id=pr.id and i.status='approved'
  where pr.id=(select auth.uid())
   and private.has_profile_role(pr.id,'candidate')
   and pr.access_mode='active'
   and (coalesce(i.registration_fee,0)=0 or exists(
    select 1 from public.payments rp where rp.inscription_id=i.id and rp.user_id=pr.id
     and rp.payment_type='inscription' and rp.status='confirmed' and rp.verified_at is not null))
   and case lower(coalesce(p_access_level,''))
    when 'free' then true
    when 'partial' then exists(select 1 from public.payments p where p.inscription_id=i.id and p.user_id=pr.id
      and p.payment_type in ('tuition','scolarite') and p.status='confirmed' and p.verified_at is not null
      group by p.user_id having sum(p.amount)>=10000)
    when 'full' then exists(select 1 from public.payments p where p.inscription_id=i.id and p.user_id=pr.id
      and p.payment_type in ('tuition','scolarite') and p.status='confirmed' and p.verified_at is not null
      group by p.user_id having sum(p.amount)>=20000)
    else false end
 );
$function$;

-- Candidate document policy function: retain premium_access and formation-scoped payment checks.
create or replace function private.candidate_can_access_document(p_document_id uuid)
returns boolean language sql stable security definer set search_path=''
as $function$
 select exists(
  select 1 from public.documents d
  join public.profiles pr on pr.id=(select auth.uid())
  where d.id=p_document_id and private.has_profile_role(pr.id,'candidate') and pr.access_mode='active'
   and (
    (d.is_premium is true and exists(select 1 from public.premium_access pa where pa.user_id=pr.id
      and pa.document_id=d.id and pa.active and (pa.expires_at is null or pa.expires_at>now())))
    or
    (d.is_premium is false and (
      (d.course_id is not null and exists(
        select 1 from public.courses c where c.id=d.course_id and c.is_published and c.formation is not null
         and exists(select 1 from public.inscriptions i where i.user_id=pr.id and i.status='approved'
          and lower(btrim(i.formation))=lower(btrim(c.formation))
          and (coalesce(i.registration_fee,0)=0 or exists(select 1 from public.payments rp
            where rp.inscription_id=i.id and rp.user_id=pr.id and rp.payment_type='inscription'
             and rp.status='confirmed' and rp.verified_at is not null)))
         and case lower(coalesce(d.access_level,''))
          when 'free' then true
          when 'partial' then private.candidate_access_level_for_formation(c.formation) in ('partial','full')
          when 'full' then private.candidate_access_level_for_formation(c.formation)='full'
          else false end))
      or
      (d.course_id is null and d.access_level='free' and exists(
        select 1 from public.inscriptions i where i.user_id=pr.id and i.status='approved'
         and (coalesce(i.registration_fee,0)=0 or exists(select 1 from public.payments rp
          where rp.inscription_id=i.id and rp.user_id=pr.id and rp.payment_type='inscription'
           and rp.status='confirmed' and rp.verified_at is not null))))
    ))
   )
 );
$function$;

revoke all on function private.candidate_can_access_document(uuid) from public,anon;
grant execute on function private.candidate_can_access_document(uuid) to authenticated,service_role;
revoke all on function private.candidate_can_access_content_level(text) from public,anon;
grant execute on function private.candidate_can_access_content_level(text) to authenticated,service_role;
revoke all on function private.is_finance_agent() from public,anon;
grant execute on function private.is_finance_agent() to authenticated,service_role;

-- Policy names vary by historical schema; update only when the known policies exist.
do $policies$
declare r record; v_expr text;
begin
 for r in select p.polname,n.nspname,c.relname,p.polrelid,p.polqual
  from pg_policy p join pg_class c on c.oid=p.polrelid join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and (c.relname,p.polname) in
   (('courses','courses_authenticated_read'),('lessons','lessons_authenticated_read'))
 loop
  v_expr:=pg_get_expr(r.polqual,r.polrelid);
  if position('rp.verified_at' in v_expr)=0 then
   v_expr:=replace(v_expr,'(rp.status = ''confirmed''::text)',
    '((rp.status = ''confirmed''::text) AND (rp.verified_at IS NOT NULL))');
   if position('rp.verified_at' in v_expr)=0 then
    raise exception 'Policy source drift on %.%',r.relname,r.polname;
   end if;
   execute format('alter policy %I on %I.%I using (%s)',r.polname,r.nspname,r.relname,v_expr);
  end if;
 end loop;
end;
$policies$;

-- This legacy helper may not exist in older production schemas; never fail on absence.
do $legacy$
begin
 if to_regprocedure('private.candidate_access_level()') is not null then
  revoke all on function private.candidate_access_level() from public,anon,authenticated;
  grant execute on function private.candidate_access_level() to service_role;
 end if;
end;
$legacy$;

commit;
