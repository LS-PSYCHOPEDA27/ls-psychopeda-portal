-- Consolidated, preflighted administrative RPC and access-control bundle.
-- Includes the validated 2026-12-27 remediation migrations, the 2026-12-29 privacy/entitlement restorations,
-- and the 2027-01-01 service-actor payment verifier. Applied as one transaction to avoid an insecure intermediate state.
begin;
-- LS-PSYCHOPEDA production remediation: payment integrity, hybrid entitlements,
-- administrative RPCs, privacy-minimized atomic audit and Premium product mapping.
-- Prepared on remediation branch only. Do NOT apply to PRODUCTION before TEST validation.

begin;

-- A verified payment reference must remain unique under concurrent submissions.
create unique index if not exists payments_reference_nonblank_unique
  on public.payments(reference)
  where reference is not null and btrim(reference) <> '';

alter table public.payments
  add column if not exists rejection_reason text;

-- A product may unlock multiple documents. The mapping is deliberately empty
-- until the Direction confirms the exact Coffre-fort / Guides Premium catalogue.
create table if not exists public.premium_product_documents (
  service_code text not null check (service_code in ('coffre_fort','guides_premium')),
  document_id uuid not null references public.documents(id) on delete cascade,
  active boolean not null default true,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (service_code, document_id)
);
alter table public.premium_product_documents enable row level security;
revoke all on public.premium_product_documents from public, anon, authenticated;
grant select, insert, update, delete on public.premium_product_documents to service_role;

-- Durable ledger: one payment can cover several mapped documents, and several
-- purchases can be traced for the same user/document entitlement.
create table if not exists public.premium_access_payment_links (
  payment_id uuid not null references public.payments(id) on delete restrict,
  user_id uuid not null references public.profiles(id) on delete cascade,
  document_id uuid not null references public.documents(id) on delete cascade,
  service_code text not null check (service_code in ('coffre_fort','guides_premium')),
  granted_by uuid not null references public.profiles(id),
  granted_at timestamptz not null default now(),
  primary key (payment_id, document_id)
);
alter table public.premium_access_payment_links enable row level security;
revoke all on public.premium_access_payment_links from public, anon, authenticated;
grant select, insert, update, delete on public.premium_access_payment_links to service_role;

-- Keep future audit records useful without copying phone numbers, e-mails,
-- payment proofs, provider payloads, access tokens or long candidate narratives.
create or replace function public.write_admin_audit_log()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_old jsonb;
  v_new jsonb;
  v_id text;
  v_actor uuid := coalesce(auth.uid(),nullif(current_setting('app.audit_actor',true),'')::uuid);
begin
  if tg_op = 'INSERT' then
    v_old := null;
    if tg_table_name = 'payments' then
      v_new := jsonb_build_object('id',new.id,'amount',new.amount,'status',new.status,
        'payment_type',new.payment_type,'service_code',new.service_code,
        'verified_by',new.verified_by,'verified_at',new.verified_at,
        'rejection_reason',new.rejection_reason,'inscription_id',new.inscription_id,
        'diagnostic_request_id',new.diagnostic_request_id,'service_request_id',new.service_request_id);
    elsif tg_table_name = 'inscriptions' then
      v_new := jsonb_build_object('id',new.id,'formation',new.formation,'status',new.status,
        'tuition_due',new.tuition_due,'registration_fee',new.registration_fee,
        'approved_by',new.approved_by,'approved_at',new.approved_at);
    elsif tg_table_name = 'diagnostic_requests' then
      v_new := jsonb_build_object('id',new.id,'payment_status',new.payment_status,
        'request_status',new.request_status,'deliverable_status',new.deliverable_status,
        'payment_verified_at',new.payment_verified_at,'delivered_at',new.delivered_at,
        'delivered_by',new.delivered_by);
    elsif tg_table_name = 'candidate_service_requests' then
      v_new := jsonb_build_object('id',new.id,'service_type',new.service_type,
        'request_status',new.request_status,'payment_status',new.payment_status,
        'deliverable_status',new.deliverable_status,'delivered_at',new.delivered_at,
        'delivered_by',new.delivered_by);
    else
      v_new := to_jsonb(new);
    end if;
    v_id := v_new ->> 'id';
  elsif tg_op = 'UPDATE' then
    if tg_table_name = 'payments' then
      v_old := jsonb_build_object('id',old.id,'amount',old.amount,'status',old.status,
        'payment_type',old.payment_type,'service_code',old.service_code,
        'verified_by',old.verified_by,'verified_at',old.verified_at,
        'rejection_reason',old.rejection_reason,'inscription_id',old.inscription_id,
        'diagnostic_request_id',old.diagnostic_request_id,'service_request_id',old.service_request_id);
      v_new := jsonb_build_object('id',new.id,'amount',new.amount,'status',new.status,
        'payment_type',new.payment_type,'service_code',new.service_code,
        'verified_by',new.verified_by,'verified_at',new.verified_at,
        'rejection_reason',new.rejection_reason,'inscription_id',new.inscription_id,
        'diagnostic_request_id',new.diagnostic_request_id,'service_request_id',new.service_request_id);
    elsif tg_table_name = 'inscriptions' then
      v_old := jsonb_build_object('id',old.id,'formation',old.formation,'status',old.status,
        'tuition_due',old.tuition_due,'registration_fee',old.registration_fee,
        'approved_by',old.approved_by,'approved_at',old.approved_at);
      v_new := jsonb_build_object('id',new.id,'formation',new.formation,'status',new.status,
        'tuition_due',new.tuition_due,'registration_fee',new.registration_fee,
        'approved_by',new.approved_by,'approved_at',new.approved_at);
    elsif tg_table_name = 'diagnostic_requests' then
      v_old := jsonb_build_object('id',old.id,'payment_status',old.payment_status,
        'request_status',old.request_status,'deliverable_status',old.deliverable_status,
        'payment_verified_at',old.payment_verified_at,'delivered_at',old.delivered_at,
        'delivered_by',old.delivered_by);
      v_new := jsonb_build_object('id',new.id,'payment_status',new.payment_status,
        'request_status',new.request_status,'deliverable_status',new.deliverable_status,
        'payment_verified_at',new.payment_verified_at,'delivered_at',new.delivered_at,
        'delivered_by',new.delivered_by);
    elsif tg_table_name = 'candidate_service_requests' then
      v_old := jsonb_build_object('id',old.id,'service_type',old.service_type,
        'request_status',old.request_status,'payment_status',old.payment_status,
        'deliverable_status',old.deliverable_status,'delivered_at',old.delivered_at,
        'delivered_by',old.delivered_by);
      v_new := jsonb_build_object('id',new.id,'service_type',new.service_type,
        'request_status',new.request_status,'payment_status',new.payment_status,
        'deliverable_status',new.deliverable_status,'delivered_at',new.delivered_at,
        'delivered_by',new.delivered_by);
    else
      v_old := to_jsonb(old);
      v_new := to_jsonb(new);
    end if;
    v_id := coalesce(v_new ->> 'id',v_new ->> 'user_id');
  else
    if tg_table_name = 'payments' then
      v_old := jsonb_build_object('id',old.id,'amount',old.amount,'status',old.status,
        'payment_type',old.payment_type,'service_code',old.service_code,
        'verified_by',old.verified_by,'verified_at',old.verified_at,
        'rejection_reason',old.rejection_reason,'inscription_id',old.inscription_id,
        'diagnostic_request_id',old.diagnostic_request_id,'service_request_id',old.service_request_id);
    elsif tg_table_name = 'inscriptions' then
      v_old := jsonb_build_object('id',old.id,'formation',old.formation,'status',old.status,
        'tuition_due',old.tuition_due,'registration_fee',old.registration_fee,
        'approved_by',old.approved_by,'approved_at',old.approved_at);
    elsif tg_table_name = 'diagnostic_requests' then
      v_old := jsonb_build_object('id',old.id,'payment_status',old.payment_status,
        'request_status',old.request_status,'deliverable_status',old.deliverable_status,
        'payment_verified_at',old.payment_verified_at,'delivered_at',old.delivered_at,
        'delivered_by',old.delivered_by);
    elsif tg_table_name = 'candidate_service_requests' then
      v_old := jsonb_build_object('id',old.id,'service_type',old.service_type,
        'request_status',old.request_status,'payment_status',old.payment_status,
        'deliverable_status',old.deliverable_status,'delivered_at',old.delivered_at,
        'delivered_by',old.delivered_by);
    else
      v_old := to_jsonb(old);
    end if;
    v_new := null;
    v_id := coalesce(v_old ->> 'id',v_old ->> 'user_id');
  end if;

  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values(tg_table_name,coalesce(v_id,'unknown'),tg_op,v_actor,v_old,v_new);

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$function$;
revoke all on function public.write_admin_audit_log() from public, anon, authenticated;

-- Explicitly fail closed when no profile exists. The BEFORE/AFTER triggers
-- continue to stamp verified_by/verified_at and write the atomic payment audit.
create or replace function private.admin_verify_payment_internal(
  p_payment_id uuid,
  p_decision text,
  p_reason text,
  p_admin_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_role text;
  v_payment public.payments%rowtype;
  v_inscription public.inscriptions%rowtype;
  v_diag public.diagnostic_requests%rowtype;
  v_service public.candidate_service_requests%rowtype;
  v_confirmed numeric := 0;
  v_expected_service text;
  v_user_email text;
  v_now timestamptz := clock_timestamp();
  v_diag_old jsonb;
  v_service_old jsonb;
begin
  if v_actor is null or p_admin_id is distinct from v_actor then
    raise exception 'admin_session_required' using errcode='42501';
  end if;
  select pr.role into v_role from public.profiles pr where pr.id=v_actor;
  if v_role is null or v_role not in ('admin','finance_agent') then
    raise exception 'admin_role_required' using errcode='42501';
  end if;
  if p_decision not in ('confirmed','rejected') then
    raise exception 'invalid_payment_decision' using errcode='22023';
  end if;
  if p_decision='rejected' and char_length(btrim(coalesce(p_reason,'')))<3 then
    raise exception 'payment_rejection_reason_required' using errcode='22023';
  end if;

  select p.* into v_payment from public.payments p where p.id=p_payment_id for update;
  if not found then raise exception 'payment_not_found' using errcode='P0002'; end if;
  if v_payment.status <> 'pending' then
    raise exception 'payment_already_decided' using errcode='P0001';
  end if;

  select lower(u.email) into v_user_email from auth.users u where u.id=v_payment.user_id;
  if v_user_email is null then raise exception 'payment_owner_email_missing' using errcode='55000'; end if;

  if p_decision='rejected' and v_payment.diagnostic_request_id is not null then
    select d.* into v_diag from public.diagnostic_requests d
    where d.id=v_payment.diagnostic_request_id and d.user_id=v_payment.user_id for update;
    if not found or v_diag.payment_status not in ('pending','rejected')
       or v_payment.amount <> v_diag.service_amount then
      raise exception 'diagnostic_payment_mismatch' using errcode='55000';
    end if;
    v_diag_old := jsonb_build_object('payment_status',v_diag.payment_status,
      'payment_verified_at',v_diag.payment_verified_at,'request_status',v_diag.request_status);
  end if;
  if p_decision='rejected' and v_payment.service_request_id is not null then
    v_expected_service := case v_payment.service_code
      when 'plan_cadenas' then 'plan_cadenas'
      when 'moteur_urgence' then 'moteur_urgence'
      when 'coffre_fort' then 'coffre_fort'
      when 'guides_premium' then 'premium_guide'
      else null end;
    select s.* into v_service from public.candidate_service_requests s
    where s.id=v_payment.service_request_id and lower(s.email)=v_user_email
      and s.service_type=v_expected_service for update;
    if not found or v_service.payment_status not in ('pending','rejected')
       or v_payment.amount <> v_service.expected_amount then
      raise exception 'service_payment_mismatch' using errcode='55000';
    end if;
    v_service_old := jsonb_build_object('payment_status',v_service.payment_status,
      'request_status',v_service.request_status,'service_type',v_service.service_type);
  end if;

  if p_decision='confirmed' then
    if v_payment.payment_type='tuition' then
      if v_payment.service_code is distinct from 'scolarite' then
        raise exception 'tuition_service_code_mismatch' using errcode='55000';
      end if;
      if v_payment.inscription_id is null then
        raise exception 'tuition_inscription_link_required' using errcode='55000';
      end if;
      select i.* into v_inscription from public.inscriptions i
      where i.id=v_payment.inscription_id and i.user_id=v_payment.user_id
      for update;
      if not found or v_inscription.status <> 'approved' or v_inscription.tuition_due is null then
        raise exception 'tuition_inscription_not_approved' using errcode='55000';
      end if;
      select coalesce(sum(p.amount),0) into v_confirmed
      from public.payments p
      where p.inscription_id=v_inscription.id and p.user_id=v_payment.user_id
        and p.payment_type='tuition' and p.status='confirmed'
        and p.verified_at is not null and p.id<>p_payment_id;
      if v_confirmed + v_payment.amount > v_inscription.tuition_due then
        raise exception 'tuition_overpayment' using errcode='23514';
      end if;
    elsif v_payment.payment_type='inscription' then
      if v_payment.service_code is distinct from 'inscription' then
        raise exception 'registration_service_code_mismatch' using errcode='55000';
      end if;
      if v_payment.inscription_id is null then
        raise exception 'registration_inscription_link_required' using errcode='55000';
      end if;
      select i.* into v_inscription from public.inscriptions i
      where i.id=v_payment.inscription_id and i.user_id=v_payment.user_id
      for update;
      if not found or v_inscription.registration_fee is null
         or v_payment.amount <> v_inscription.registration_fee then
        raise exception 'registration_amount_mismatch' using errcode='55000';
      end if;
      select coalesce(sum(p.amount),0) into v_confirmed
      from public.payments p
      where p.inscription_id=v_inscription.id and p.user_id=v_payment.user_id
        and p.payment_type='inscription' and p.status='confirmed'
        and p.verified_at is not null and p.id<>p_payment_id;
      if v_confirmed + v_payment.amount > v_inscription.registration_fee then
        raise exception 'registration_overpayment' using errcode='23514';
      end if;
    elsif v_payment.payment_type='auscultation' then
      if v_payment.service_code is distinct from 'auscultation' then
        raise exception 'diagnostic_service_code_mismatch' using errcode='55000';
      end if;
      if v_payment.diagnostic_request_id is null then
        raise exception 'diagnostic_request_link_required' using errcode='55000';
      end if;
      select d.* into v_diag from public.diagnostic_requests d
      where d.id=v_payment.diagnostic_request_id and d.user_id=v_payment.user_id
      for update;
      if not found or v_diag.payment_status not in ('pending','rejected')
         or v_payment.amount <> v_diag.service_amount then
        raise exception 'diagnostic_payment_mismatch' using errcode='55000';
      end if;
      v_diag_old := jsonb_build_object('payment_status',v_diag.payment_status,
        'payment_verified_at',v_diag.payment_verified_at,'request_status',v_diag.request_status);
    else
      v_expected_service := case v_payment.service_code
        when 'plan_cadenas' then 'plan_cadenas'
        when 'moteur_urgence' then 'moteur_urgence'
        when 'coffre_fort' then 'coffre_fort'
        when 'guides_premium' then 'premium_guide'
        else null end;
      if v_expected_service is null or v_payment.service_request_id is null then
        raise exception 'service_payment_link_required' using errcode='55000';
      end if;
      select s.* into v_service from public.candidate_service_requests s
      where s.id=v_payment.service_request_id
        and lower(s.email)=v_user_email
        and s.service_type=v_expected_service
      for update;
      if not found or v_service.payment_status not in ('pending','rejected')
         or v_payment.amount <> v_service.expected_amount then
        raise exception 'service_payment_mismatch' using errcode='55000';
      end if;
      v_service_old := jsonb_build_object('payment_status',v_service.payment_status,
        'request_status',v_service.request_status,'service_type',v_service.service_type);
      if v_payment.payment_type in ('coffre_fort','guides_premium') then
        if v_payment.service_code is distinct from v_payment.payment_type
           or (v_payment.payment_type='coffre_fort' and v_payment.amount<>1000)
           or (v_payment.payment_type='guides_premium' and v_payment.amount<>5000) then
          raise exception 'premium_payment_mismatch' using errcode='55000';
        end if;
      elsif v_payment.payment_type <> 'other' then
        raise exception 'unsupported_payment_type' using errcode='22023';
      end if;
    end if;
  end if;

  update public.payments
  set status=p_decision,
      confirmed_at=case when p_decision='confirmed' then v_now else null end,
      rejection_reason=case when p_decision='rejected' then left(btrim(p_reason),500) else null end
  where id=p_payment_id
  returning * into v_payment;
  -- set_payment_verification() trigger stamps verified_by and verified_at;
  -- payments_audit_log trigger records the minimal old/new payment snapshot.

  if v_payment.diagnostic_request_id is not null then
    update public.diagnostic_requests
    set payment_status=p_decision,
        payment_verified_by=v_actor,
        payment_verified_at=v_now,
        payment_rejection_reason=case when p_decision='rejected' then left(btrim(p_reason),500) else null end,
        updated_at=v_now
    where id=v_payment.diagnostic_request_id and user_id=v_payment.user_id;
    if not found then raise exception 'diagnostic_payment_link_lost' using errcode='55000'; end if;
    insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
    values('diagnostic_requests',v_payment.diagnostic_request_id::text,'payment_'||p_decision,v_actor,
      v_diag_old,
      jsonb_build_object('payment_status',p_decision,'payment_verified_at',v_now));
  end if;

  if v_payment.service_request_id is not null then
    update public.candidate_service_requests
    set payment_status=p_decision,updated_at=v_now
    where id=v_payment.service_request_id and lower(email)=v_user_email;
    if not found then raise exception 'service_payment_link_lost' using errcode='55000'; end if;
    insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
    values('candidate_service_requests',v_payment.service_request_id::text,'payment_'||p_decision,v_actor,
      v_service_old,
      jsonb_build_object('payment_status',p_decision));
  end if;

  return jsonb_build_object('ok',true,'payment_id',p_payment_id,'status',p_decision,
    'verified_by',v_actor,'verified_at',v_payment.verified_at,
    'rejection_reason',case when p_decision='rejected' then left(btrim(p_reason),500) else null end);
end;
$function$;

-- Keep the exposed PostgREST entry point SECURITY INVOKER. The protected
-- implementation lives in the non-exposed private schema; auth.uid() remains
-- the end-user JWT subject through this wrapper.
grant usage on schema private to authenticated, service_role;
revoke all on function private.admin_verify_payment_internal(uuid,text,text,uuid) from public, anon;
grant execute on function private.admin_verify_payment_internal(uuid,text,text,uuid)
  to authenticated, service_role;

-- The TEST database historically exposed this RPC as boolean, while
-- PRODUCTION exposes jsonb. Preserve the existing return contract per project.
do $migration$
declare
  v_return_type text;
begin
  select pg_get_function_result(p.oid) into v_return_type
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname='admin_verify_payment'
    and pg_get_function_identity_arguments(p.oid)='p_payment_id uuid, p_decision text, p_reason text, p_admin_id uuid'
  limit 1;
  drop function if exists public.admin_verify_payment(uuid,text,text,uuid);
  if v_return_type='boolean' then
    execute $ddl$
      create function public.admin_verify_payment(
        p_payment_id uuid,p_decision text,p_reason text,p_admin_id uuid
      ) returns boolean language sql security invoker set search_path=''
      as $body$
        select coalesce((private.admin_verify_payment_internal(p_payment_id,p_decision,p_reason,p_admin_id)->>'ok')::boolean,false);
      $body$
    $ddl$;
  else
    execute $ddl$
      create function public.admin_verify_payment(
        p_payment_id uuid,p_decision text,p_reason text,p_admin_id uuid
      ) returns jsonb language sql security invoker set search_path=''
      as $body$
        select private.admin_verify_payment_internal(p_payment_id,p_decision,p_reason,p_admin_id);
      $body$
    $ddl$;
  end if;
end;
$migration$;
revoke all on function public.admin_verify_payment(uuid,text,text,uuid) from public, anon;
grant execute on function public.admin_verify_payment(uuid,text,text,uuid) to authenticated, service_role;

-- Registration approval requires the confirmed, verified registration payment
-- linked to THIS inscription, not merely another inscription of the same user.
create or replace function private.admin_update_candidate_inscription_internal(
  p_inscription_id uuid,
  p_status text,
  p_admin_note text,
  p_tuition_due integer,
  p_registration_fee integer,
  p_admin_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_old public.inscriptions%rowtype;
  v_new public.inscriptions%rowtype;
  v_paid numeric := 0;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_status not in ('approved','rejected','pending') then
    raise exception 'invalid_inscription_status' using errcode='22023';
  end if;
  select * into v_old from public.inscriptions where id=p_inscription_id for update;
  if not found then raise exception 'inscription_not_found' using errcode='P0002'; end if;
  if v_old.status='approved' and p_status<>'approved' then
    raise exception 'approved_inscription_cannot_be_reopened' using errcode='55000';
  end if;
  if p_status='approved' then
    if p_tuition_due is null or p_tuition_due<=0
       or p_registration_fee is null or p_registration_fee<0 then
      raise exception 'invalid_inscription_amounts' using errcode='22023';
    end if;
    select coalesce(sum(p.amount),0) into v_paid
    from public.payments p
    where p.inscription_id=p_inscription_id
      and p.user_id=v_old.user_id
      and p.payment_type='inscription'
      and p.status='confirmed'
      and p.verified_at is not null;
    if v_paid < p_registration_fee then
      raise exception 'registration_payment_not_confirmed' using errcode='55000';
    end if;
  end if;
  perform set_config('app.audit_actor',p_admin_id::text,true);
  update public.inscriptions
  set status=p_status,
      admin_note=nullif(left(btrim(coalesce(p_admin_note,'')),500),''),
      tuition_due=case when p_status='approved' then p_tuition_due else tuition_due end,
      registration_fee=case when p_status='approved' then p_registration_fee else registration_fee end,
      approved_by=case when p_status='approved' then p_admin_id else null end,
      approved_at=case when p_status='approved' then clock_timestamp() else null end,
      updated_at=clock_timestamp()
  where id=p_inscription_id
  returning * into v_new;
  -- inscriptions_audit_log trigger records a privacy-minimized atomic audit row.
  return jsonb_build_object('ok',true,'inscription_id',p_inscription_id,
    'status',v_new.status,'approved_at',v_new.approved_at);
end;
$function$;
-- Preserve TEST's historical boolean return and PRODUCTION's jsonb return.
do $migration$
declare v_return_type text;
begin
  select pg_get_function_result(p.oid) into v_return_type
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname='admin_update_candidate_inscription'
    and pg_get_function_identity_arguments(p.oid)='p_inscription_id uuid, p_status text, p_admin_note text, p_tuition_due integer, p_registration_fee integer, p_admin_id uuid'
  limit 1;
  drop function if exists public.admin_update_candidate_inscription(uuid,text,text,integer,integer,uuid);
  if v_return_type='boolean' then
    execute $ddl$
      create function public.admin_update_candidate_inscription(
        p_inscription_id uuid,p_status text,p_admin_note text,p_tuition_due integer,
        p_registration_fee integer,p_admin_id uuid
      ) returns boolean language sql security invoker set search_path=''
      as $body$
        select coalesce((private.admin_update_candidate_inscription_internal(
          p_inscription_id,p_status,p_admin_note,p_tuition_due,p_registration_fee,p_admin_id)->>'ok')::boolean,false);
      $body$
    $ddl$;
  else
    execute $ddl$
      create function public.admin_update_candidate_inscription(
        p_inscription_id uuid,p_status text,p_admin_note text,p_tuition_due integer,
        p_registration_fee integer,p_admin_id uuid
      ) returns jsonb language sql security invoker set search_path=''
      as $body$
        select private.admin_update_candidate_inscription_internal(
          p_inscription_id,p_status,p_admin_note,p_tuition_due,p_registration_fee,p_admin_id);
      $body$
    $ddl$;
  end if;
end;
$migration$;
revoke all on function private.admin_update_candidate_inscription_internal(uuid,text,text,integer,integer,uuid)
  from public, anon, authenticated;
grant execute on function private.admin_update_candidate_inscription_internal(uuid,text,text,integer,integer,uuid)
  to service_role;
revoke all on function public.admin_update_candidate_inscription(uuid,text,text,integer,integer,uuid)
  from public, anon, authenticated;
grant execute on function public.admin_update_candidate_inscription(uuid,text,text,integer,integer,uuid)
  to service_role;

-- Premium entitlement: only a verified matching product payment may unlock a
-- document explicitly mapped to that product. The mapping table starts empty.
create or replace function private.admin_grant_premium_access_internal(
  p_payment_id uuid,
  p_document_id uuid,
  p_admin_id uuid,
  p_expires_at timestamptz default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_payment public.payments%rowtype;
  v_document public.documents%rowtype;
  v_old public.premium_access%rowtype;
  v_new public.premium_access%rowtype;
  v_code text;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_expires_at is not null and p_expires_at<=now() then
    raise exception 'premium_expiry_must_be_future' using errcode='22023';
  end if;
  select * into v_payment from public.payments where id=p_payment_id for update;
  if not found or v_payment.status<>'confirmed' or v_payment.verified_at is null then
    raise exception 'payment_not_confirmed' using errcode='55000';
  end if;
  if not exists(select 1 from public.profiles pr where pr.id=v_payment.user_id
    and pr.role='candidate' and pr.access_mode='active') then
    raise exception 'premium_candidate_not_active' using errcode='55000';
  end if;
  if v_payment.payment_type not in ('coffre_fort','guides_premium')
     or v_payment.service_code is distinct from v_payment.payment_type
     or (v_payment.payment_type='coffre_fort' and v_payment.amount<>1000)
     or (v_payment.payment_type='guides_premium' and v_payment.amount<>5000) then
    raise exception 'payment_not_premium' using errcode='22023';
  end if;
  v_code:=v_payment.payment_type;
  select * into v_document from public.documents where id=p_document_id for share;
  if not found or v_document.is_premium is not true then
    raise exception 'premium_document_required' using errcode='22023';
  end if;
  if not exists(select 1 from public.premium_product_documents m
    where m.service_code=v_code and m.document_id=p_document_id and m.active) then
    raise exception 'premium_document_not_in_product' using errcode='42501';
  end if;
  select * into v_old from public.premium_access
  where user_id=v_payment.user_id and document_id=p_document_id for update;
  insert into public.premium_access(user_id,document_id,active,expires_at)
  values(v_payment.user_id,p_document_id,true,p_expires_at)
  on conflict(user_id,document_id)
  do update set active=true,expires_at=excluded.expires_at
  returning * into v_new;
  insert into public.premium_access_payment_links(payment_id,user_id,document_id,service_code,granted_by)
  values(p_payment_id,v_payment.user_id,p_document_id,v_code,p_admin_id)
  on conflict(payment_id,document_id) do nothing;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('premium_access',v_payment.user_id::text||':'||p_document_id::text,'grant',p_admin_id,
    case when v_old.id is null then null else jsonb_build_object('active',v_old.active,'expires_at',v_old.expires_at) end,
    jsonb_build_object('active',v_new.active,'expires_at',v_new.expires_at,
      'payment_id',p_payment_id,'service_code',v_code));
  return jsonb_build_object('ok',true,'user_id',v_new.user_id,'document_id',v_new.document_id,
    'active',v_new.active,'expires_at',v_new.expires_at);
end;
$function$;
-- Preserve TEST's historical boolean return and PRODUCTION's jsonb return.
do $migration$
declare v_return_type text;
begin
  select pg_get_function_result(p.oid) into v_return_type
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname='admin_grant_premium_access'
    and pg_get_function_identity_arguments(p.oid)='p_payment_id uuid, p_document_id uuid, p_admin_id uuid, p_expires_at timestamp with time zone'
  limit 1;
  drop function if exists public.admin_grant_premium_access(uuid,uuid,uuid,timestamptz);
  if v_return_type='boolean' then
    execute $ddl$
      create function public.admin_grant_premium_access(
        p_payment_id uuid,p_document_id uuid,p_admin_id uuid,p_expires_at timestamptz default null
      ) returns boolean language sql security invoker set search_path=''
      as $body$
        select coalesce((private.admin_grant_premium_access_internal(
          p_payment_id,p_document_id,p_admin_id,p_expires_at)->>'ok')::boolean,false);
      $body$
    $ddl$;
  else
    execute $ddl$
      create function public.admin_grant_premium_access(
        p_payment_id uuid,p_document_id uuid,p_admin_id uuid,p_expires_at timestamptz default null
      ) returns jsonb language sql security invoker set search_path=''
      as $body$
        select private.admin_grant_premium_access_internal(
          p_payment_id,p_document_id,p_admin_id,p_expires_at);
      $body$
    $ddl$;
  end if;
end;
$migration$;
revoke all on function private.admin_grant_premium_access_internal(uuid,uuid,uuid,timestamptz)
  from public, anon, authenticated;
grant execute on function private.admin_grant_premium_access_internal(uuid,uuid,uuid,timestamptz)
  to service_role;
revoke all on function public.admin_grant_premium_access(uuid,uuid,uuid,timestamptz)
  from public, anon, authenticated;
grant execute on function public.admin_grant_premium_access(uuid,uuid,uuid,timestamptz)
  to service_role;

-- Administrative course, lesson and announcement RPCs.
create or replace function public.admin_upsert_course(
  p_course_id uuid,p_subject text,p_formation text,p_title text,p_description text,
  p_access_level text,p_is_published boolean,p_sort_order integer,p_admin_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare v_id uuid; v_old jsonb; v_new jsonb;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_subject not in ('logique','sgfp','psychopedagogie','opaj','culture_generale')
     or char_length(btrim(coalesce(p_formation,''))) not between 2 and 160
     or char_length(btrim(coalesce(p_title,''))) not between 3 and 180
     or p_access_level not in ('free','partial','full')
     or coalesce(p_sort_order,0)<0 then
    raise exception 'invalid_course' using errcode='22023';
  end if;
  if p_course_id is null then
    insert into public.courses(subject,formation,title,description,access_level,is_published,sort_order)
    values(p_subject,left(btrim(p_formation),160),left(btrim(p_title),180),
      nullif(btrim(coalesce(p_description,'')),''),p_access_level,coalesce(p_is_published,false),coalesce(p_sort_order,0))
    returning id into v_id;
    v_old:=null;
  else
    select jsonb_build_object('subject',c.subject,'formation',c.formation,'title',c.title,
      'access_level',c.access_level,'is_published',c.is_published,'sort_order',c.sort_order)
    into v_old from public.courses c where c.id=p_course_id for update;
    if not found then raise exception 'course_not_found' using errcode='P0002'; end if;
    update public.courses set subject=p_subject,formation=left(btrim(p_formation),160),
      title=left(btrim(p_title),180),description=nullif(btrim(coalesce(p_description,'')),''),
      access_level=p_access_level,is_published=coalesce(p_is_published,false),
      sort_order=coalesce(p_sort_order,0)
    where id=p_course_id returning id into v_id;
  end if;
  select jsonb_build_object('subject',c.subject,'formation',c.formation,'title',c.title,
    'access_level',c.access_level,'is_published',c.is_published,'sort_order',c.sort_order)
  into v_new from public.courses c where c.id=v_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('courses',v_id::text,case when p_course_id is null then 'created' else 'updated' end,p_admin_id,v_old,v_new);
  return v_id;
end;
$function$;

create or replace function public.admin_upsert_lesson(
  p_lesson_id uuid,p_course_id uuid,p_title text,p_body_md text,p_position integer,
  p_access_level text,p_is_published boolean,p_admin_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare v_id uuid; v_old jsonb; v_new jsonb; v_course_published boolean;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if char_length(btrim(coalesce(p_title,''))) not between 3 and 180
     or char_length(btrim(coalesce(p_body_md,''))) not between 3 and 30000
     or p_access_level not in ('free','partial','full')
     or coalesce(p_position,0)<0 then
    raise exception 'invalid_lesson' using errcode='22023';
  end if;
  if p_lesson_id is not null then
    select jsonb_build_object('course_id',l.course_id,'title',l.title,'position',l.position,
      'access_level',l.access_level,'is_published',l.is_published)
    into v_old from public.lessons l where l.id=p_lesson_id for update;
    if not found then raise exception 'lesson_not_found' using errcode='P0002'; end if;
  end if;
  select c.is_published into v_course_published from public.courses c
  where c.id=p_course_id for share;
  if not found then raise exception 'course_not_found' using errcode='P0002'; end if;
  if coalesce(p_is_published,false) and not coalesce(v_course_published,false) then
    raise exception 'published_lesson_requires_published_course' using errcode='55000';
  end if;
  if p_lesson_id is null then
    insert into public.lessons(course_id,title,body_md,position,access_level,is_published)
    values(p_course_id,left(btrim(p_title),180),btrim(p_body_md),coalesce(p_position,0),
      p_access_level,coalesce(p_is_published,false)) returning id into v_id;
  else
    update public.lessons set course_id=p_course_id,title=left(btrim(p_title),180),
      body_md=btrim(p_body_md),position=coalesce(p_position,0),access_level=p_access_level,
      is_published=coalesce(p_is_published,false),updated_at=clock_timestamp()
    where id=p_lesson_id returning id into v_id;
  end if;
  select jsonb_build_object('course_id',l.course_id,'title',l.title,'position',l.position,
    'access_level',l.access_level,'is_published',l.is_published)
  into v_new from public.lessons l where l.id=v_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('lessons',v_id::text,case when p_lesson_id is null then 'created' else 'updated' end,p_admin_id,v_old,v_new);
  return v_id;
end;
$function$;

create or replace function public.admin_upsert_announcement(
  p_announcement_id uuid,p_title text,p_body text,p_audience text,p_is_published boolean,
  p_publish_at timestamptz,p_expires_at timestamptz,p_admin_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_id uuid; v_old jsonb; v_new jsonb; v_publish timestamptz:=coalesce(p_publish_at,now());
  v_pub boolean:=coalesce(p_is_published,false);
  v_has_content boolean; v_has_published boolean;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if char_length(btrim(coalesce(p_title,''))) not between 3 and 180
     or char_length(btrim(coalesce(p_body,''))) not between 3 and 8000
     or p_audience not in ('all','candidates')
     or (p_expires_at is not null and p_expires_at<=v_publish) then
    raise exception 'invalid_announcement' using errcode='22023';
  end if;
  select exists(select 1 from information_schema.columns where table_schema='public'
      and table_name='announcements' and column_name='content'),
    exists(select 1 from information_schema.columns where table_schema='public'
      and table_name='announcements' and column_name='published')
  into v_has_content,v_has_published;

  if p_announcement_id is not null then
    select jsonb_build_object('title',a.title,'audience',a.audience,
      'is_published',a.is_published,'publish_at',a.publish_at,'expires_at',a.expires_at)
    into v_old from public.announcements a where a.id=p_announcement_id for update;
    if not found then raise exception 'announcement_not_found' using errcode='P0002'; end if;
  end if;

  if p_announcement_id is null then
    if v_has_content and v_has_published then
      execute 'insert into public.announcements(title,content,published,body,audience,is_published,publish_at,expires_at,created_by)
        values($1,$2,$3,$2,$4,$3,$5,$6,$7) returning id'
      into v_id using left(btrim(p_title),180),btrim(p_body),v_pub,p_audience,v_publish,p_expires_at,p_admin_id;
    else
      execute 'insert into public.announcements(title,body,audience,is_published,publish_at,expires_at,created_by)
        values($1,$2,$3,$4,$5,$6,$7) returning id'
      into v_id using left(btrim(p_title),180),btrim(p_body),p_audience,v_pub,v_publish,p_expires_at,p_admin_id;
    end if;
  else
    if v_has_content and v_has_published then
      execute 'update public.announcements set title=$1,content=$2,published=$3,body=$2,
        audience=$4,is_published=$3,publish_at=$5,expires_at=$6,updated_at=clock_timestamp() where id=$7'
      using left(btrim(p_title),180),btrim(p_body),v_pub,p_audience,v_publish,p_expires_at,p_announcement_id;
    else
      execute 'update public.announcements set title=$1,body=$2,audience=$3,
        is_published=$4,publish_at=$5,expires_at=$6,updated_at=clock_timestamp() where id=$7'
      using left(btrim(p_title),180),btrim(p_body),p_audience,v_pub,v_publish,p_expires_at,p_announcement_id;
    end if;
    v_id:=p_announcement_id;
  end if;

  select jsonb_build_object('title',a.title,'audience',a.audience,
    'is_published',a.is_published,'publish_at',a.publish_at,'expires_at',a.expires_at)
  into v_new from public.announcements a where a.id=v_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('announcements',v_id::text,case when p_announcement_id is null then 'created' else 'updated' end,
    p_admin_id,v_old,v_new);
  return v_id;
end;
$function$;

create or replace function public.admin_update_diagnostic_request(
  p_diagnostic_request_id uuid,p_request_status text,p_admin_note text,p_admin_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare v_old_status text; v_payment_status text;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_request_status not in ('received','in_review','cancelled') then
    raise exception 'invalid_diagnostic_request_status' using errcode='22023';
  end if;
  select d.request_status,d.payment_status into v_old_status,v_payment_status
  from public.diagnostic_requests d where d.id=p_diagnostic_request_id for update;
  if not found then raise exception 'diagnostic_request_not_found' using errcode='P0002'; end if;
  if v_old_status in ('completed','cancelled') then
    if v_old_status=p_request_status then return true; end if;
    raise exception 'diagnostic_request_already_closed' using errcode='55000';
  end if;
  if v_old_status='received' and p_request_status not in ('received','in_review','cancelled')
     or v_old_status='in_review' and p_request_status not in ('in_review','cancelled') then
    raise exception 'invalid_diagnostic_transition' using errcode='55000';
  end if;
  if v_old_status=p_request_status then return true; end if;
  update public.diagnostic_requests set request_status=p_request_status,
    admin_note=nullif(left(btrim(coalesce(p_admin_note,'')),1000),''),
    updated_at=clock_timestamp() where id=p_diagnostic_request_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('diagnostic_requests',p_diagnostic_request_id::text,'status_'||p_request_status,p_admin_id,
    jsonb_build_object('request_status',v_old_status,'payment_status',v_payment_status),
    jsonb_build_object('request_status',p_request_status,'payment_status',v_payment_status));
  return true;
end;
$function$;

create or replace function public.admin_complete_diagnostic_with_deliverable(
  p_diagnostic_request_id uuid,p_deliverable_note text,p_admin_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare v_old public.diagnostic_requests%rowtype;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if char_length(btrim(coalesce(p_deliverable_note,'')))<5 then
    raise exception 'deliverable_required' using errcode='22023';
  end if;
  select * into v_old from public.diagnostic_requests where id=p_diagnostic_request_id for update;
  if not found then raise exception 'diagnostic_request_not_found' using errcode='P0002'; end if;
  if v_old.request_status in ('completed','cancelled') then
    raise exception 'diagnostic_request_already_closed' using errcode='55000';
  end if;
  if v_old.request_status not in ('received','in_review')
     or v_old.payment_status<>'confirmed'
     or v_old.payment_verified_at is null
     or v_old.payment_verified_by is null
     or not exists(select 1 from public.payments p
       where p.diagnostic_request_id=v_old.id and p.user_id=v_old.user_id
         and p.payment_type='auscultation' and p.status='confirmed'
         and p.verified_at is not null and p.amount=v_old.service_amount) then
    raise exception 'diagnostic_payment_required' using errcode='55000';
  end if;
  update public.diagnostic_requests set request_status='completed',
    deliverable_status='delivered',deliverable_note=btrim(p_deliverable_note),
    delivered_at=clock_timestamp(),delivered_by=p_admin_id,updated_at=clock_timestamp()
  where id=p_diagnostic_request_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('diagnostic_requests',p_diagnostic_request_id::text,'completed_deliverable_delivered',p_admin_id,
    jsonb_build_object('request_status',v_old.request_status,'payment_status',v_old.payment_status,
      'deliverable_status',v_old.deliverable_status),
    jsonb_build_object('request_status','completed','payment_status',v_old.payment_status,
      'deliverable_status','delivered','delivered_at',clock_timestamp()));
  return true;
end;
$function$;

create or replace function public.admin_review_urgent_engine_reservation(
  p_reservation_id uuid,p_decision text,p_admin_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_res public.urgent_engine_reservations%rowtype;
  v_campaign public.urgent_engine_campaigns%rowtype;
  v_slot integer;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_decision not in ('approved','rejected') then
    raise exception 'invalid_eligibility_decision' using errcode='22023';
  end if;
  select * into v_res from public.urgent_engine_reservations where id=p_reservation_id for update;
  if not found then raise exception 'urgent_reservation_not_found' using errcode='P0002'; end if;
  if p_decision='approved' and v_res.eligibility_status='approved'
     and v_res.reservation_status in ('reserved','fulfilled') and v_res.slot_number is not null then
    return jsonb_build_object('ok',true,'status',v_res.reservation_status,
      'slot_number',v_res.slot_number,'idempotent',true);
  end if;
  if p_decision='rejected' and v_res.eligibility_status='rejected'
     and v_res.reservation_status='cancelled' then
    return jsonb_build_object('ok',true,'status','cancelled','idempotent',true);
  end if;
  if v_res.eligibility_status<>'pending' or v_res.reservation_status<>'pending' then
    raise exception 'urgent_reservation_already_reviewed' using errcode='55000';
  end if;
  select * into v_campaign from public.urgent_engine_campaigns
  where id=v_res.campaign_id for update;
  if not found then raise exception 'urgent_campaign_not_found' using errcode='P0002'; end if;
  if p_decision='rejected' then
    update public.urgent_engine_reservations set eligibility_status='rejected',
      reservation_status='cancelled',slot_number=null,reviewed_by=p_admin_id,
      reviewed_at=clock_timestamp(),updated_at=clock_timestamp()
    where id=p_reservation_id;
  else
    if not v_campaign.is_active or v_campaign.starts_at is null or v_campaign.ends_at is null
       or v_campaign.starts_at>now() or v_campaign.ends_at<=now() then
      raise exception 'urgent_campaign_not_open' using errcode='55000';
    end if;
    select s into v_slot from generate_series(1,v_campaign.capacity) s
    where not exists(select 1 from public.urgent_engine_reservations r
      where r.campaign_id=v_campaign.id and r.slot_number=s
        and r.reservation_status in ('reserved','fulfilled'))
    order by s limit 1;
    if v_slot is null then raise exception 'urgent_campaign_full' using errcode='55000'; end if;
    update public.urgent_engine_reservations set eligibility_status='approved',
      reservation_status='reserved',slot_number=v_slot,reviewed_by=p_admin_id,
      reviewed_at=clock_timestamp(),updated_at=clock_timestamp()
    where id=p_reservation_id;
  end if;
  select * into v_res from public.urgent_engine_reservations where id=p_reservation_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('urgent_engine_reservations',p_reservation_id::text,'eligibility_'||p_decision,p_admin_id,
    jsonb_build_object('eligibility_status','pending','reservation_status','pending','slot_number',null),
    jsonb_build_object('eligibility_status',v_res.eligibility_status,
      'reservation_status',v_res.reservation_status,'slot_number',v_res.slot_number));
  return jsonb_build_object('ok',true,'status',v_res.reservation_status,
    'eligibility_status',v_res.eligibility_status,'slot_number',v_res.slot_number);
end;
$function$;

create or replace function public.admin_upsert_urgent_engine_campaign(
  p_campaign_id uuid,p_campaign_code text,p_title text,p_capacity integer,
  p_is_active boolean,p_starts_at timestamptz,p_ends_at timestamptz,p_admin_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare v_id uuid; v_old jsonb; v_new jsonb; v_allocated integer;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if char_length(btrim(coalesce(p_campaign_code,''))) not between 3 and 80
     or char_length(btrim(coalesce(p_title,''))) not between 3 and 180
     or p_capacity not between 1 and 15
     or p_starts_at is null or p_ends_at is null or p_ends_at<=p_starts_at then
    raise exception 'invalid_urgent_campaign' using errcode='22023';
  end if;
  if p_campaign_id is null then
    insert into public.urgent_engine_campaigns(campaign_code,title,capacity,is_active,starts_at,ends_at)
    values(left(btrim(p_campaign_code),80),left(btrim(p_title),180),p_capacity,
      coalesce(p_is_active,false),p_starts_at,p_ends_at) returning id into v_id;
    v_old:=null;
  else
    select jsonb_build_object('campaign_code',c.campaign_code,'title',c.title,
      'capacity',c.capacity,'is_active',c.is_active,'starts_at',c.starts_at,'ends_at',c.ends_at)
    into v_old from public.urgent_engine_campaigns c where c.id=p_campaign_id for update;
    if not found then raise exception 'urgent_campaign_not_found' using errcode='P0002'; end if;
    select count(*) into v_allocated from public.urgent_engine_reservations r
    where r.campaign_id=p_campaign_id and r.reservation_status in ('reserved','fulfilled');
    if v_allocated>p_capacity or exists(select 1 from public.urgent_engine_reservations r
      where r.campaign_id=p_campaign_id and r.reservation_status in ('reserved','fulfilled')
        and r.slot_number>p_capacity) then
      raise exception 'capacity_below_allocated_slots' using errcode='55000';
    end if;
    update public.urgent_engine_campaigns set campaign_code=left(btrim(p_campaign_code),80),
      title=left(btrim(p_title),180),capacity=p_capacity,is_active=coalesce(p_is_active,false),
      starts_at=p_starts_at,ends_at=p_ends_at
    where id=p_campaign_id returning id into v_id;
  end if;
  select jsonb_build_object('campaign_code',c.campaign_code,'title',c.title,
    'capacity',c.capacity,'is_active',c.is_active,'starts_at',c.starts_at,'ends_at',c.ends_at)
  into v_new from public.urgent_engine_campaigns c where c.id=v_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('urgent_engine_campaigns',v_id::text,
    case when p_campaign_id is null then 'created' else 'updated' end,p_admin_id,v_old,v_new);
  return v_id;
end;
$function$;

-- Every new administrative RPC is callable only through service_role, with
-- the human administrator independently checked inside the function.
revoke all on function public.admin_upsert_course(uuid,text,text,text,text,text,boolean,integer,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_upsert_lesson(uuid,uuid,text,text,integer,text,boolean,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_upsert_announcement(uuid,text,text,text,boolean,timestamptz,timestamptz,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_update_diagnostic_request(uuid,text,text,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_complete_diagnostic_with_deliverable(uuid,text,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_review_urgent_engine_reservation(uuid,text,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_upsert_urgent_engine_campaign(uuid,text,text,integer,boolean,timestamptz,timestamptz,uuid)
  from public,anon,authenticated;
grant execute on function public.admin_upsert_course(uuid,text,text,text,text,text,boolean,integer,uuid) to service_role;
grant execute on function public.admin_upsert_lesson(uuid,uuid,text,text,integer,text,boolean,uuid) to service_role;
grant execute on function public.admin_upsert_announcement(uuid,text,text,text,boolean,timestamptz,timestamptz,uuid) to service_role;
grant execute on function public.admin_update_diagnostic_request(uuid,text,text,uuid) to service_role;
grant execute on function public.admin_complete_diagnostic_with_deliverable(uuid,text,uuid) to service_role;
grant execute on function public.admin_review_urgent_engine_reservation(uuid,text,uuid) to service_role;
grant execute on function public.admin_upsert_urgent_engine_campaign(uuid,text,text,integer,boolean,timestamptz,timestamptz,uuid) to service_role;

-- Hybrid access is tied to verified tuition paid against approved inscriptions.
create or replace function private.candidate_can_access_content_level(p_access_level text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1 from public.profiles pr
    where pr.id=(select auth.uid()) and pr.role='candidate' and pr.access_mode='active'
      and case lower(coalesce(p_access_level,''))
        when 'free' then true
        when 'partial' then exists(
          select 1 from public.payments p
          join public.inscriptions i on i.id=p.inscription_id
            and i.user_id=pr.id and i.status='approved'
          where p.user_id=pr.id and p.payment_type='tuition'
            and p.status='confirmed' and p.verified_at is not null
          group by p.user_id having sum(p.amount)>=10000
        )
        when 'full' then exists(
          select 1 from public.payments p
          join public.inscriptions i on i.id=p.inscription_id
            and i.user_id=pr.id and i.status='approved'
          where p.user_id=pr.id and p.payment_type='tuition'
            and p.status='confirmed' and p.verified_at is not null
          group by p.user_id having sum(p.amount)>=20000
        )
        else false
      end
  );
$function$;

create or replace function private.get_tuition_snapshot(p_user_id uuid)
returns table(confirmed_tuition_total numeric,threshold_reached_at timestamptz,balance_due_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $function$
  with ordered_payments as (
    select p.verified_at,
      sum(p.amount) over(order by p.verified_at,p.id rows between unbounded preceding and current row) running_total
    from public.payments p
    join public.inscriptions i on i.id=p.inscription_id and i.user_id=p_user_id and i.status='approved'
    where p.user_id=p_user_id and p.payment_type='tuition'
      and p.status='confirmed' and p.verified_at is not null
  ), threshold as (
    select min(verified_at) reached_at from ordered_payments where running_total>=10000
  ), total as (
    select coalesce(sum(p.amount),0)::numeric amount
    from public.payments p
    join public.inscriptions i on i.id=p.inscription_id and i.user_id=p_user_id and i.status='approved'
    where p.user_id=p_user_id and p.payment_type='tuition'
      and p.status='confirmed' and p.verified_at is not null
  )
  select total.amount,threshold.reached_at,
    case when threshold.reached_at is null then null
      else (date_trunc('month',threshold.reached_at)+interval '2 months'-interval '1 day')::timestamptz end
  from total cross join threshold;
$function$;

-- Align document row reads with the same verified hybrid gate. Premium
-- documents remain separately granted through the mapped product entitlement.
drop policy if exists documents_read_entitled_admin on public.documents;
create policy documents_read_entitled_admin
on public.documents for select to authenticated
using (
  (select private.is_admin())
  or exists (
    select 1 from public.profiles pr
    where pr.id=(select auth.uid())
      and pr.role='candidate'
      and pr.access_mode='active'
      and (
        (not documents.is_premium
          and (select private.candidate_can_access_content_level(documents.access_level)))
        or
        (documents.is_premium and exists(
          select 1 from public.premium_access pa
          where pa.document_id=documents.id and pa.user_id=(select auth.uid())
            and pa.active and (pa.expires_at is null or pa.expires_at>now())
        ))
      )
  )
);

-- Storage file reads must enforce the same hybrid/premium entitlement as rows.
drop policy if exists ls_premium_read_authorized on storage.objects;
drop policy if exists lsps_premium_documents_access on storage.objects;
drop policy if exists documents_storage_read_entitled on storage.objects;
create policy documents_storage_read_entitled
on storage.objects for select to authenticated
using (
  bucket_id in ('ls-ressources','ls-premium','premium-documents')
  and (
    (select private.is_admin())
    or exists (
      select 1 from public.documents d
      join public.profiles pr on pr.id=(select auth.uid())
      where d.storage_path=objects.name
        and pr.role='candidate'
        and pr.access_mode='active'
        and (
          (
            bucket_id in ('ls-ressources','premium-documents')
            and d.is_premium is false
            and (select private.candidate_can_access_content_level(d.access_level))
          )
          or
          (
            bucket_id in ('ls-premium','premium-documents')
            and d.is_premium is true
            and exists (
              select 1 from public.premium_access pa
              where pa.document_id=d.id
                and pa.user_id=(select auth.uid())
                and pa.active
                and (pa.expires_at is null or pa.expires_at>now())
            )
          )
        )
    )
  )
);

-- NEXT VERIFIED MIGRATION

-- The audit writer is a trigger-only SECURITY DEFINER function, never a public RPC.
revoke all on function public.write_admin_audit_log() from public, anon, authenticated;


-- NEXT VERIFIED MIGRATION

-- Extend the course catalogue to the approved LS-PSYCHOPEDA tracks.
-- Existing rows were checked: PRODUCTION currently contains only subject=sgfp;
-- TEST contains no course rows.
alter table public.courses drop constraint if exists courses_subject_check;
alter table public.courses
  add constraint courses_subject_check
  check (subject = any (array[
    'logique','sgfp','psychopedagogie','opaj','mise_au_net','culture_generale',
    'francais','mathematiques','biologie','ecm','tests_psychotechnique'
  ]::text[])) not valid;
alter table public.courses validate constraint courses_subject_check;

create or replace function public.admin_upsert_course(
  p_course_id uuid,p_subject text,p_formation text,p_title text,p_description text,
  p_access_level text,p_is_published boolean,p_sort_order integer,p_admin_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare v_id uuid; v_old jsonb; v_new jsonb;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_subject is null or p_subject not in ('logique','sgfp','psychopedagogie','opaj','mise_au_net',
       'culture_generale','francais','mathematiques','biologie','ecm','tests_psychotechnique')
     or char_length(btrim(coalesce(p_formation,''))) not between 2 and 160
     or char_length(btrim(coalesce(p_title,''))) not between 3 and 180
     or p_access_level is null or p_access_level not in ('free','partial','full')
     or coalesce(p_sort_order,0)<0 then
    raise exception 'invalid_course' using errcode='22023';
  end if;
  if p_course_id is null then
    insert into public.courses(subject,formation,title,description,access_level,is_published,sort_order)
    values(p_subject,left(btrim(p_formation),160),left(btrim(p_title),180),
      nullif(btrim(coalesce(p_description,'')),''),p_access_level,coalesce(p_is_published,false),coalesce(p_sort_order,0))
    returning id into v_id;
    v_old:=null;
  else
    select jsonb_build_object('subject',c.subject,'formation',c.formation,'title',c.title,
      'access_level',c.access_level,'is_published',c.is_published,'sort_order',c.sort_order)
    into v_old from public.courses c where c.id=p_course_id for update;
    if not found then raise exception 'course_not_found' using errcode='P0002'; end if;
    update public.courses set subject=p_subject,formation=left(btrim(p_formation),160),
      title=left(btrim(p_title),180),description=nullif(btrim(coalesce(p_description,'')),''),
      access_level=p_access_level,is_published=coalesce(p_is_published,false),
      sort_order=coalesce(p_sort_order,0)
    where id=p_course_id returning id into v_id;
  end if;
  select jsonb_build_object('subject',c.subject,'formation',c.formation,'title',c.title,
    'access_level',c.access_level,'is_published',c.is_published,'sort_order',c.sort_order)
  into v_new from public.courses c where c.id=v_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('courses',v_id::text,case when p_course_id is null then 'created' else 'updated' end,p_admin_id,v_old,v_new);
  return v_id;
end;
$function$;
revoke all on function public.admin_upsert_course(uuid,text,text,text,text,text,boolean,integer,uuid)
  from public,anon,authenticated;
grant execute on function public.admin_upsert_course(uuid,text,text,text,text,text,boolean,integer,uuid)
  to service_role;

-- Once approved, tuition_due and registration_fee are immutable through the
-- ordinary inscription workflow. Any exceptional adjustment needs a separate,
-- explicitly audited adjustment operation.
create or replace function public.guard_approved_inscription_amounts()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if old.status='approved'
     and (new.tuition_due is distinct from old.tuition_due
       or new.registration_fee is distinct from old.registration_fee) then
    raise exception 'approved_inscription_amounts_locked' using errcode='55000';
  end if;
  return new;
end;
$function$;
revoke all on function public.guard_approved_inscription_amounts() from public,anon,authenticated;
drop trigger if exists inscriptions_guard_approved_amounts on public.inscriptions;
create trigger inscriptions_guard_approved_amounts
before update of tuition_due,registration_fee on public.inscriptions
for each row execute function public.guard_approved_inscription_amounts();


-- NEXT VERIFIED MIGRATION

-- Convert remaining administrative writes from best-effort REST + audit
-- into atomic SECURITY DEFINER RPCs. All RPCs validate the human admin and are
-- executable only by service_role from the authenticated Edge Functions.

-- Align the video and homework subject catalogues with course catalogue.
alter table public.video_library drop constraint if exists video_library_subject_check;
alter table public.video_library add constraint video_library_subject_check
  check (subject = any (array[
    'logique','sgfp','psychopedagogie','opaj','mise_au_net','culture_generale',
    'francais','mathematiques','biologie','ecm','tests_psychotechnique'
  ]::text[])) not valid;
alter table public.video_library validate constraint video_library_subject_check;

alter table public.homework_assignments drop constraint if exists homework_assignments_subject_check;
alter table public.homework_assignments add constraint homework_assignments_subject_check
  check (subject = any (array[
    'logique','sgfp','psychopedagogie','opaj','mise_au_net','culture_generale',
    'francais','mathematiques','biologie','ecm','tests_psychotechnique'
  ]::text[])) not valid;
alter table public.homework_assignments validate constraint homework_assignments_subject_check;

create or replace function public.admin_upsert_video(
  p_video_id uuid,p_title text,p_description text,p_subject text,p_formation text,
  p_content_type text,p_provider text,p_playback_url text,p_access_level text,
  p_is_published boolean,p_position integer,p_admin_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare v_id uuid; v_old jsonb; v_new jsonb; v_published boolean:=coalesce(p_is_published,false);
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if char_length(btrim(coalesce(p_title,''))) not between 3 and 180
     or p_subject is null or p_subject not in ('logique','sgfp','psychopedagogie','opaj','mise_au_net',
       'culture_generale','francais','mathematiques','biologie','ecm','tests_psychotechnique')
     or char_length(coalesce(p_description,''))>3000
     or char_length(coalesce(p_formation,''))>160
     or char_length(coalesce(p_playback_url,''))>2000
     or p_content_type is null or p_content_type not in ('cours','correction','methodologie','evaluation','rattrapage')
     or p_provider is null or p_provider not in ('unconfigured','self_hosted','youtube_unlisted','vimeo','other')
     or p_access_level is null or p_access_level not in ('free','partial','full')
     or coalesce(p_position,0)<0
     or (p_playback_url is not null and p_playback_url !~* '^https://')
     or (v_published and (p_provider='unconfigured' or nullif(btrim(coalesce(p_playback_url,'')),'') is null))
     or (p_access_level in ('partial','full') and char_length(btrim(coalesce(p_formation,'')))<2) then
    raise exception 'invalid_video' using errcode='22023';
  end if;
  if p_video_id is null then
    insert into public.video_library(title,description,subject,formation,content_type,provider,
      playback_url,access_level,is_published,position,created_by,updated_at)
    values(left(btrim(p_title),180),nullif(btrim(coalesce(p_description,'')),''),p_subject,
      nullif(btrim(coalesce(p_formation,'')),''),p_content_type,p_provider,
      nullif(btrim(coalesce(p_playback_url,'')),''),p_access_level,v_published,
      coalesce(p_position,0),p_admin_id,clock_timestamp())
    returning id into v_id;
    v_old:=null;
  else
    select jsonb_build_object('title',v.title,'subject',v.subject,'formation',v.formation,
      'content_type',v.content_type,'provider',v.provider,'access_level',v.access_level,
      'is_published',v.is_published,'position',v.position)
    into v_old from public.video_library v where v.id=p_video_id for update;
    if not found then raise exception 'video_not_found' using errcode='P0002'; end if;
    update public.video_library set title=left(btrim(p_title),180),
      description=nullif(btrim(coalesce(p_description,'')),''),subject=p_subject,
      formation=nullif(btrim(coalesce(p_formation,'')),''),content_type=p_content_type,
      provider=p_provider,playback_url=nullif(btrim(coalesce(p_playback_url,'')),''),
      access_level=p_access_level,is_published=v_published,position=coalesce(p_position,0),
      updated_at=clock_timestamp()
    where id=p_video_id returning id into v_id;
  end if;
  select jsonb_build_object('title',v.title,'subject',v.subject,'formation',v.formation,
    'content_type',v.content_type,'provider',v.provider,'access_level',v.access_level,
    'is_published',v.is_published,'position',v.position)
  into v_new from public.video_library v where v.id=v_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('video_library',v_id::text,case when p_video_id is null then 'created' else 'updated' end,
    p_admin_id,v_old,v_new);
  return v_id;
end;
$function$;

create or replace function public.admin_upsert_homework(
  p_assignment_id uuid,p_title text,p_instructions text,p_subject text,p_formation text,
  p_assignment_type text,p_due_at timestamptz,p_is_published boolean,p_admin_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare v_id uuid; v_old jsonb; v_new jsonb;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if char_length(btrim(coalesce(p_title,''))) not between 3 and 180
     or char_length(btrim(coalesce(p_instructions,''))) not between 3 and 12000
     or p_subject is null or p_subject not in ('logique','sgfp','psychopedagogie','opaj','mise_au_net',
       'culture_generale','francais','mathematiques','biologie','ecm','tests_psychotechnique')
     or char_length(btrim(coalesce(p_formation,''))) not between 2 and 160
     or p_assignment_type is null or p_assignment_type not in ('devoir','evaluation','examen_blanc','positionnement') then
    raise exception 'invalid_homework_assignment' using errcode='22023';
  end if;
  if p_assignment_id is null then
    insert into public.homework_assignments(title,instructions,subject,formation,assignment_type,
      due_at,is_published,created_by)
    values(left(btrim(p_title),180),btrim(p_instructions),p_subject,left(btrim(p_formation),160),
      p_assignment_type,p_due_at,coalesce(p_is_published,false),p_admin_id)
    returning id into v_id;
    v_old:=null;
  else
    select jsonb_build_object('title',h.title,'subject',h.subject,'formation',h.formation,
      'assignment_type',h.assignment_type,'due_at',h.due_at,'is_published',h.is_published)
    into v_old from public.homework_assignments h where h.id=p_assignment_id for update;
    if not found then raise exception 'homework_assignment_not_found' using errcode='P0002'; end if;
    update public.homework_assignments set title=left(btrim(p_title),180),
      instructions=btrim(p_instructions),subject=p_subject,formation=left(btrim(p_formation),160),
      assignment_type=p_assignment_type,due_at=p_due_at,is_published=coalesce(p_is_published,false)
    where id=p_assignment_id returning id into v_id;
  end if;
  select jsonb_build_object('title',h.title,'subject',h.subject,'formation',h.formation,
    'assignment_type',h.assignment_type,'due_at',h.due_at,'is_published',h.is_published)
  into v_new from public.homework_assignments h where h.id=v_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('homework_assignments',v_id::text,
    case when p_assignment_id is null then 'created' else 'updated' end,p_admin_id,v_old,v_new);
  return v_id;
end;
$function$;

create or replace function public.admin_return_homework_submission(
  p_submission_id uuid,p_feedback text,p_admin_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare v_old_status text;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if char_length(btrim(coalesce(p_feedback,''))) not between 5 and 5000 then
    raise exception 'invalid_homework_feedback' using errcode='22023';
  end if;
  select s.status into v_old_status from public.homework_submissions s
  where s.id=p_submission_id for update;
  if not found then raise exception 'homework_submission_not_found' using errcode='P0002'; end if;
  if v_old_status='returned' then raise exception 'homework_already_returned' using errcode='55000'; end if;
  if v_old_status not in ('submitted','received','in_correction') then
    raise exception 'invalid_homework_transition' using errcode='55000';
  end if;
  update public.homework_submissions set feedback=btrim(p_feedback),
    status='returned',returned_at=clock_timestamp() where id=p_submission_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('homework_submissions',p_submission_id::text,'feedback_returned',p_admin_id,
    jsonb_build_object('status',v_old_status),
    jsonb_build_object('status','returned','feedback_length',char_length(btrim(p_feedback))));
  return true;
end;
$function$;

create or replace function public.admin_update_support_ticket(
  p_ticket_id uuid,p_status text,p_message text,p_admin_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare v_old_status text; v_new_resolved_at timestamptz;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_status is null or p_status not in ('received','in_progress','waiting_candidate','resolved','closed')
     or char_length(coalesce(p_message,''))>5000 then
    raise exception 'invalid_support_ticket_update' using errcode='22023';
  end if;
  select t.status,t.resolved_at into v_old_status,v_new_resolved_at
  from public.support_tickets t where t.id=p_ticket_id for update;
  if not found then raise exception 'support_ticket_not_found' using errcode='P0002'; end if;
  if v_old_status='closed' and p_status<>'closed'
     or v_old_status='resolved' and p_status not in ('resolved','closed')
     or v_old_status='received' and p_status not in ('received','in_progress','waiting_candidate','resolved','closed')
     or v_old_status='in_progress' and p_status not in ('in_progress','waiting_candidate','resolved','closed')
     or v_old_status='waiting_candidate' and p_status not in ('waiting_candidate','in_progress','resolved','closed') then
    raise exception 'invalid_support_ticket_transition' using errcode='55000';
  end if;
  if p_status in ('resolved','closed') then
    v_new_resolved_at:=coalesce(v_new_resolved_at,clock_timestamp());
  end if;
  update public.support_tickets set status=p_status,resolved_at=v_new_resolved_at,
    updated_at=clock_timestamp() where id=p_ticket_id;
  if nullif(btrim(coalesce(p_message,'')),'') is not null then
    insert into public.support_ticket_messages(ticket_id,sender_id,sender_role,message)
    values(p_ticket_id,p_admin_id,'admin',btrim(p_message));
  end if;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('support_tickets',p_ticket_id::text,'status_'||p_status,p_admin_id,
    jsonb_build_object('status',v_old_status),
    jsonb_build_object('status',p_status,'reply_added',nullif(btrim(coalesce(p_message,'')),'') is not null,
      'reply_length',char_length(coalesce(p_message,''))));
  return true;
end;
$function$;

create or replace function public.admin_update_payment_adjustment(
  p_request_id uuid,p_status text,p_note text,p_resolution_reference text,p_admin_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare v_old public.payment_adjustment_requests%rowtype; v_new public.payment_adjustment_requests%rowtype;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_status is null or p_status not in ('approved','rejected','processed')
     or char_length(coalesce(p_note,''))>2000
     or char_length(coalesce(p_resolution_reference,''))>160 then
    raise exception 'invalid_adjustment_decision' using errcode='22023';
  end if;
  select * into v_old from public.payment_adjustment_requests
  where id=p_request_id for update;
  if not found then raise exception 'payment_adjustment_not_found' using errcode='P0002'; end if;
  if p_status in ('approved','rejected') and v_old.status<>'pending' then
    raise exception 'invalid_adjustment_transition' using errcode='55000';
  end if;
  if p_status='processed' and v_old.status<>'approved' then
    raise exception 'adjustment_must_be_approved_before_processing' using errcode='55000';
  end if;
  if p_status='rejected' and char_length(btrim(coalesce(p_note,'')))<5 then
    raise exception 'adjustment_rejection_note_required' using errcode='22023';
  end if;
  if p_status='processed' and (char_length(btrim(coalesce(p_note,'')))<5
     or char_length(btrim(coalesce(p_resolution_reference,'')))<3) then
    raise exception 'adjustment_resolution_required' using errcode='22023';
  end if;
  update public.payment_adjustment_requests set status=p_status,
    decision_note=case when p_status in ('approved','rejected') then nullif(btrim(p_note),'') else decision_note end,
    resolution_reference=case when p_status='processed' then btrim(p_resolution_reference) else resolution_reference end,
    resolution_note=case when p_status='processed' then btrim(p_note) else resolution_note end,
    decided_by=p_admin_id,decided_at=clock_timestamp(),updated_at=clock_timestamp()
  where id=p_request_id returning * into v_new;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('payment_adjustment_requests',p_request_id::text,p_status||'_adjustment',p_admin_id,
    jsonb_build_object('status',v_old.status,'adjustment_type',v_old.adjustment_type,
      'amount',v_old.amount,'resolution_reference',v_old.resolution_reference),
    jsonb_build_object('status',v_new.status,'adjustment_type',v_new.adjustment_type,
      'amount',v_new.amount,'resolution_reference',v_new.resolution_reference));
  return true;
end;
$function$;

revoke all on function public.admin_upsert_video(uuid,text,text,text,text,text,text,text,text,boolean,integer,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_upsert_homework(uuid,text,text,text,text,text,timestamptz,boolean,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_return_homework_submission(uuid,text,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_update_support_ticket(uuid,text,text,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_update_payment_adjustment(uuid,text,text,text,uuid)
  from public,anon,authenticated;
grant execute on function public.admin_upsert_video(uuid,text,text,text,text,text,text,text,text,boolean,integer,uuid)
  to service_role;
grant execute on function public.admin_upsert_homework(uuid,text,text,text,text,text,timestamptz,boolean,uuid)
  to service_role;
grant execute on function public.admin_return_homework_submission(uuid,text,uuid)
  to service_role;
grant execute on function public.admin_update_support_ticket(uuid,text,text,uuid)
  to service_role;
grant execute on function public.admin_update_payment_adjustment(uuid,text,text,text,uuid)
  to service_role;


-- NEXT VERIFIED MIGRATION

-- Close the document Storage read gap in both project bucket naming schemes.
drop policy if exists ls_premium_read_authorized on storage.objects;
drop policy if exists lsps_premium_documents_access on storage.objects;
drop policy if exists documents_storage_read_entitled on storage.objects;
create policy documents_storage_read_entitled
on storage.objects for select to authenticated
using (
  bucket_id in ('ls-ressources','ls-premium','premium-documents')
  and (
    (select private.is_admin())
    or exists (
      select 1 from public.documents d
      join public.profiles pr on pr.id=(select auth.uid())
      where d.storage_path=objects.name
        and pr.role='candidate'
        and pr.access_mode='active'
        and (
          (
            bucket_id in ('ls-ressources','premium-documents')
            and d.is_premium is false
            and (select private.candidate_can_access_content_level(d.access_level))
          )
          or
          (
            bucket_id in ('ls-premium','premium-documents')
            and d.is_premium is true
            and exists (
              select 1 from public.premium_access pa
              where pa.document_id=d.id
                and pa.user_id=(select auth.uid())
                and pa.active
                and (pa.expires_at is null or pa.expires_at>now())
            )
          )
        )
    )
  )
);

drop policy if exists documents_read_entitled_admin on public.documents;
create policy documents_read_entitled_admin
on public.documents for select to authenticated
using (
  (select private.is_admin())
  or exists (
    select 1 from public.profiles pr
    where pr.id=(select auth.uid())
      and pr.role='candidate'
      and pr.access_mode='active'
      and (
        (not documents.is_premium
          and (select private.candidate_can_access_content_level(documents.access_level)))
        or
        (documents.is_premium and exists(
          select 1 from public.premium_access pa
          where pa.document_id=documents.id and pa.user_id=(select auth.uid())
            and pa.active and (pa.expires_at is null or pa.expires_at>now())
        ))
      )
  )
);


-- NEXT VERIFIED MIGRATION

-- Email-only account claim for legacy pre-registrations.
-- The historical table has no email identity; linking therefore requires an
-- administrator's manual identity check after the candidate confirms email.

create table if not exists public.candidate_pre_registrations (
  id uuid primary key default gen_random_uuid(),
  full_name text not null check (char_length(btrim(full_name)) between 2 and 160),
  registration_paid_at date not null,
  registration_amount integer not null default 2000 check (registration_amount=2000),
  registration_validation_status text not null default 'prevalidated'
    check (registration_validation_status in ('prevalidated','claimed','cancelled')),
  validation_basis text not null,
  validated_by uuid not null references auth.users(id),
  validated_at timestamptz not null default now(),
  phone text unique,
  auth_user_id uuid unique references auth.users(id) on delete set null,
  account_claimed_at timestamptz,
  tuition_advance_amount integer not null default 0 check (tuition_advance_amount>=0),
  tuition_advance_paid_at date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  account_claimed_by uuid references public.profiles(id) on delete set null,
  constraint tuition_advance_pair_check check (
    (tuition_advance_amount=0 and tuition_advance_paid_at is null)
    or (tuition_advance_amount>0 and tuition_advance_paid_at is not null)
  )
);
alter table public.candidate_pre_registrations
  add column if not exists account_claimed_by uuid references public.profiles(id) on delete set null;
alter table public.candidate_pre_registrations enable row level security;
drop policy if exists candidate_pre_registrations_admin_only on public.candidate_pre_registrations;
create policy candidate_pre_registrations_admin_only
on public.candidate_pre_registrations for all to authenticated
using ((select private.is_admin()))
with check ((select private.is_admin()));
revoke all on public.candidate_pre_registrations from public,anon,authenticated;
grant select,insert,update,delete on public.candidate_pre_registrations to service_role;

-- Retire the legacy phone-JWT self-claim. It no longer links or changes records.
create or replace function public.claim_candidate_pre_registration()
returns jsonb
language sql
security invoker
set search_path = ''
as $function$
  select jsonb_build_object(
    'claimed',false,
    'manual_review_required',true,
    'message','Les anciens dossiers sont liés par un administrateur après vérification manuelle.'
  );
$function$;
revoke all on function public.claim_candidate_pre_registration() from public,anon;
grant execute on function public.claim_candidate_pre_registration() to authenticated;

create or replace function public.admin_link_candidate_pre_registration(
  p_registration_id uuid,
  p_candidate_user_id uuid,
  p_verification_note text,
  p_admin_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_registration public.candidate_pre_registrations%rowtype;
  v_email text;
  v_email_confirmed_at timestamptz;
  v_role text;
begin
  if p_admin_id is null or not exists(
    select 1 from public.profiles where id=p_admin_id and role='admin'
  ) then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_registration_id is null or p_candidate_user_id is null
     or char_length(btrim(coalesce(p_verification_note,''))) not between 10 and 500 then
    raise exception 'invalid_pre_registration_link' using errcode='22023';
  end if;

  select * into v_registration
  from public.candidate_pre_registrations
  where id=p_registration_id
  for update;
  if not found then
    raise exception 'pre_registration_not_found' using errcode='P0002';
  end if;

  if v_registration.registration_validation_status='claimed'
     and v_registration.auth_user_id=p_candidate_user_id then
    return jsonb_build_object('linked',true,'idempotent',true,
      'registration_id',p_registration_id,'candidate_user_id',p_candidate_user_id);
  end if;
  if v_registration.registration_validation_status<>'prevalidated'
     or v_registration.auth_user_id is not null then
    raise exception 'pre_registration_not_claimable' using errcode='55000';
  end if;

  select u.email,u.email_confirmed_at into v_email,v_email_confirmed_at
  from auth.users u where u.id=p_candidate_user_id;
  if not found or nullif(btrim(coalesce(v_email,'')),'') is null
     or v_email_confirmed_at is null then
    raise exception 'candidate_email_not_verified' using errcode='55000';
  end if;
  select pr.role into v_role from public.profiles pr where pr.id=p_candidate_user_id;
  if v_role is distinct from 'candidate' then
    raise exception 'candidate_profile_required' using errcode='42501';
  end if;
  if exists(select 1 from public.candidate_pre_registrations x
    where x.auth_user_id=p_candidate_user_id and x.id<>p_registration_id) then
    raise exception 'candidate_already_linked' using errcode='23505';
  end if;

  update public.candidate_pre_registrations
  set auth_user_id=p_candidate_user_id,
      account_claimed_at=clock_timestamp(),
      account_claimed_by=p_admin_id,
      registration_validation_status='claimed',
      updated_at=clock_timestamp()
  where id=p_registration_id;

  insert into public.admin_audit_log(
    table_name,record_id,action,actor_user_id,old_data,new_data
  ) values(
    'candidate_pre_registrations',p_registration_id::text,'email_account_linked',p_admin_id,
    jsonb_build_object('registration_validation_status',v_registration.registration_validation_status,
      'auth_user_id',v_registration.auth_user_id),
    jsonb_build_object('registration_validation_status','claimed',
      'auth_user_id',p_candidate_user_id,'account_claimed_by',p_admin_id,
      'verification_note',left(btrim(p_verification_note),500))
  );

  return jsonb_build_object('linked',true,'registration_id',p_registration_id,
    'candidate_user_id',p_candidate_user_id,'candidate_email',v_email);
end;
$function$;
revoke all on function public.admin_link_candidate_pre_registration(uuid,uuid,text,uuid)
  from public,anon,authenticated;
grant execute on function public.admin_link_candidate_pre_registration(uuid,uuid,text,uuid)
  to service_role;


-- NEXT VERIFIED MIGRATION

-- Keep TEST profiles schema compatible with the official candidate list API.
alter table public.profiles add column if not exists candidate_code text;


-- NEXT VERIFIED MIGRATION

create schema if not exists private;
create table if not exists private.daily_exercise_visitor_token_rate_limits (
  scope text not null check (scope in ('ip_hour','ip_day','device_hour','device_day')),
  key_hash text not null check (key_hash ~ '^[0-9a-f]{64}$'),
  window_started_at timestamptz not null,
  hit_count integer not null check (hit_count>=1),
  updated_at timestamptz not null default now(),
  primary key(scope,key_hash)
);
alter table private.daily_exercise_visitor_token_rate_limits enable row level security;
revoke all on table private.daily_exercise_visitor_token_rate_limits from public,anon,authenticated,service_role;
create index if not exists daily_exercise_visitor_token_rate_limits_updated_at_idx
  on private.daily_exercise_visitor_token_rate_limits(updated_at);

create or replace function public.consume_daily_exercise_visitor_token_rate_limit(
  p_ip_hash text,p_device_hash text
)
returns table(
  allowed boolean,hits_ip_hour integer,hits_ip_day integer,
  hits_device_hour integer,hits_device_day integer,retry_after_seconds integer
)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_now timestamptz:=clock_timestamp();
  v_scope text; v_key text; v_window integer; v_limit integer;
  v_start timestamptz; v_hits integer;
  v_allowed boolean:=true; v_retry integer:=0;
  v_ip_hour integer:=0; v_ip_day integer:=0;
  v_device_hour integer:=0; v_device_day integer:=0;
begin
  if p_ip_hash is null or p_ip_hash !~ '^[0-9a-f]{64}$'
     or p_device_hash is null or p_device_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'invalid_visitor_rate_limit_key' using errcode='22023';
  end if;

  delete from private.daily_exercise_visitor_token_rate_limits
  where updated_at < v_now - interval '7 days';

  for v_scope,v_key,v_window,v_limit in
    select * from (values
      ('ip_hour',p_ip_hash,3600,100),
      ('ip_day',p_ip_hash,86400,500),
      ('device_hour',p_device_hash,3600,10),
      ('device_day',p_device_hash,86400,30)
    ) as limits(scope,key_hash,window_seconds,limit_count)
  loop
    v_start:=to_timestamp(floor(extract(epoch from v_now)/v_window)*v_window);
    insert into private.daily_exercise_visitor_token_rate_limits
      (scope,key_hash,window_started_at,hit_count,updated_at)
    values(v_scope,v_key,v_start,1,v_now)
    on conflict(scope,key_hash) do update
      set window_started_at=case
            when private.daily_exercise_visitor_token_rate_limits.window_started_at
                 + make_interval(secs=>v_window)<=v_now
            then excluded.window_started_at
            else private.daily_exercise_visitor_token_rate_limits.window_started_at end,
          hit_count=case
            when private.daily_exercise_visitor_token_rate_limits.window_started_at
                 + make_interval(secs=>v_window)<=v_now
            then 1
            else private.daily_exercise_visitor_token_rate_limits.hit_count+1 end,
          updated_at=v_now
    returning window_started_at,hit_count into v_start,v_hits;

    if v_scope='ip_hour' then v_ip_hour:=v_hits; end if;
    if v_scope='ip_day' then v_ip_day:=v_hits; end if;
    if v_scope='device_hour' then v_device_hour:=v_hits; end if;
    if v_scope='device_day' then v_device_day:=v_hits; end if;

    if v_hits>v_limit then
      v_allowed:=false;
      v_retry:=greatest(v_retry,ceil(extract(epoch from
        (v_start+make_interval(secs=>v_window)-v_now)))::integer);
    end if;
  end loop;

  return query select v_allowed,v_ip_hour,v_ip_day,v_device_hour,v_device_day,v_retry;
end;
$function$;
revoke all on function public.consume_daily_exercise_visitor_token_rate_limit(text,text)
  from public,anon,authenticated;
grant execute on function public.consume_daily_exercise_visitor_token_rate_limit(text,text)
  to service_role;


-- NEXT VERIFIED MIGRATION

alter table public.daily_exercises drop constraint if exists daily_exercises_subject_check;
alter table public.daily_exercises
  add constraint daily_exercises_subject_check
  check (subject = any (array[
    'logique','sgfp','psychopedagogie','opaj','mise_au_net','culture_generale',
    'francais','mathematiques','biologie','ecm','tests_psychotechnique'
  ]::text[])) not valid;
alter table public.daily_exercises validate constraint daily_exercises_subject_check;

create or replace function public.admin_upsert_daily_exercise(
  p_exercise_id text,p_exercise_date date,p_subject text,p_title text,p_question text,
  p_options jsonb,p_answer_index smallint,p_explanation text,p_position integer,
  p_is_published boolean,p_admin_id uuid
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_old jsonb;
  v_options_count integer;
  v_invalid_options integer;
begin
  if p_admin_id is null or not exists(
    select 1 from public.profiles where id=p_admin_id and role='admin'
  ) then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_subject is null or p_subject not in (
      'logique','sgfp','psychopedagogie','opaj','mise_au_net','culture_generale',
      'francais','mathematiques','biologie','ecm','tests_psychotechnique'
    )
    or p_exercise_id is null or char_length(p_exercise_id) not between 1 and 120
    or char_length(btrim(coalesce(p_title,''))) not between 3 and 180
    or char_length(btrim(coalesce(p_question,''))) not between 5 and 4000
    or jsonb_typeof(p_options) is distinct from 'array'
    or p_answer_index is null or p_answer_index not between 0 and 3
    or char_length(btrim(coalesce(p_explanation,''))) not between 3 and 5000
    or coalesce(p_position,0)<0 then
    raise exception 'invalid_daily_exercise' using errcode='22023';
  end if;
  select count(*) into v_options_count from jsonb_array_elements(p_options);
  select count(*) into v_invalid_options
  from jsonb_array_elements_text(p_options) as option(value)
  where char_length(btrim(coalesce(option.value,''))) not between 1 and 500;
  if v_options_count<>4 or v_invalid_options>0 then
    raise exception 'invalid_daily_exercise_options' using errcode='22023';
  end if;

  select to_jsonb(e) into v_old
  from public.daily_exercises e where e.id=p_exercise_id for update;

  insert into public.daily_exercises(
    id,exercise_date,subject,title,question,options,answer_index,
    explanation,position,is_published,created_by
  ) values(
    p_exercise_id,coalesce(p_exercise_date,current_date),p_subject,
    left(btrim(p_title),180),btrim(p_question),p_options,p_answer_index,
    btrim(p_explanation),coalesce(p_position,0),coalesce(p_is_published,false),p_admin_id
  )
  on conflict(id) do update set
    exercise_date=excluded.exercise_date,subject=excluded.subject,title=excluded.title,
    question=excluded.question,options=excluded.options,answer_index=excluded.answer_index,
    explanation=excluded.explanation,position=excluded.position,
    is_published=excluded.is_published,updated_at=clock_timestamp();

  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('daily_exercises',p_exercise_id,
    case when v_old is null then 'created' else 'updated' end,p_admin_id,v_old,
    (select to_jsonb(e) from public.daily_exercises e where e.id=p_exercise_id));
  return p_exercise_id;
end;
$function$;
revoke all on function public.admin_upsert_daily_exercise(text,date,text,text,text,jsonb,smallint,text,integer,boolean,uuid)
  from public,anon,authenticated;
grant execute on function public.admin_upsert_daily_exercise(text,date,text,text,text,jsonb,smallint,text,integer,boolean,uuid)
  to service_role;


-- NEXT VERIFIED MIGRATION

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

-- NEXT VERIFIED MIGRATION

-- Restrict payment verification to the trusted server-side Edge Function.
-- The Edge Function validates the caller's JWT and role. This wrapper is callable
-- only by service_role, validates p_admin_id again, then scopes auth.uid() locally.
begin;
do $migration$
declare v_return_type text;
begin
 select pg_get_function_result(p.oid) into v_return_type
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.proname='admin_verify_payment'
  and pg_get_function_identity_arguments(p.oid)='p_payment_id uuid, p_decision text, p_reason text, p_admin_id uuid'
 limit 1;
 drop function if exists public.admin_verify_payment(uuid,text,text,uuid);
 if v_return_type='boolean' then
  execute $ddl$
   create function public.admin_verify_payment(
    p_payment_id uuid,p_decision text,p_reason text,p_admin_id uuid
   ) returns boolean
   language plpgsql security definer set search_path=''
   as $body$
   begin
    if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role in ('admin','finance_agent')) then
     raise exception 'admin_role_required' using errcode='42501';
    end if;
    perform set_config('request.jwt.claim.sub',p_admin_id::text,true);
    return coalesce((private.admin_verify_payment_internal(p_payment_id,p_decision,p_reason,p_admin_id)->>'ok')::boolean,false);
   end;
   $body$
  $ddl$;
 else
  execute $ddl$
   create function public.admin_verify_payment(
    p_payment_id uuid,p_decision text,p_reason text,p_admin_id uuid
   ) returns jsonb
   language plpgsql security definer set search_path=''
   as $body$
   begin
    if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role in ('admin','finance_agent')) then
     raise exception 'admin_role_required' using errcode='42501';
    end if;
    perform set_config('request.jwt.claim.sub',p_admin_id::text,true);
    return private.admin_verify_payment_internal(p_payment_id,p_decision,p_reason,p_admin_id);
   end;
   $body$
  $ddl$;
 end if;
end;
$migration$;
revoke all on function public.admin_verify_payment(uuid,text,text,uuid) from public,anon,authenticated;
grant execute on function public.admin_verify_payment(uuid,text,text,uuid) to service_role;
revoke all on function private.admin_verify_payment_internal(uuid,text,text,uuid) from public,anon,authenticated;
grant execute on function private.admin_verify_payment_internal(uuid,text,text,uuid) to service_role;

-- NEXT VERIFIED MIGRATION

create or replace function public.write_admin_audit_log()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_old jsonb;
  v_new jsonb;
  v_id text;
  v_actor uuid := coalesce(auth.uid(),nullif(current_setting('app.audit_actor',true),'')::uuid);
begin
  if tg_op = 'INSERT' then
    v_old := null;
    if tg_table_name = 'payments' then
      v_new := jsonb_build_object('id',new.id,'amount',new.amount,'status',new.status,
        'payment_type',new.payment_type,'service_code',new.service_code,
        'verified_by',new.verified_by,'verified_at',new.verified_at,
        'rejection_reason',new.rejection_reason,'inscription_id',new.inscription_id,
        'diagnostic_request_id',new.diagnostic_request_id,'service_request_id',new.service_request_id);
    elsif tg_table_name = 'inscriptions' then
      v_new := jsonb_build_object('id',new.id,'formation',new.formation,'status',new.status,
        'tuition_due',new.tuition_due,'registration_fee',new.registration_fee,
        'approved_by',new.approved_by,'approved_at',new.approved_at);
    elsif tg_table_name = 'diagnostic_requests' then
      v_new := jsonb_build_object('id',new.id,'payment_status',new.payment_status,
        'request_status',new.request_status,'deliverable_status',new.deliverable_status,
        'payment_verified_at',new.payment_verified_at,'delivered_at',new.delivered_at,
        'delivered_by',new.delivered_by);
    elsif tg_table_name = 'candidate_service_requests' then
      v_new := jsonb_build_object('id',new.id,'service_type',new.service_type,
        'request_status',new.request_status,'payment_status',new.payment_status,
        'deliverable_status',new.deliverable_status,'delivered_at',new.delivered_at,
        'delivered_by',new.delivered_by);
    else
      v_new := to_jsonb(new);
    end if;
    v_id := v_new ->> 'id';
  elsif tg_op = 'UPDATE' then
    if tg_table_name = 'payments' then
      v_old := jsonb_build_object('id',old.id,'amount',old.amount,'status',old.status,
        'payment_type',old.payment_type,'service_code',old.service_code,
        'verified_by',old.verified_by,'verified_at',old.verified_at,
        'rejection_reason',old.rejection_reason,'inscription_id',old.inscription_id,
        'diagnostic_request_id',old.diagnostic_request_id,'service_request_id',old.service_request_id);
      v_new := jsonb_build_object('id',new.id,'amount',new.amount,'status',new.status,
        'payment_type',new.payment_type,'service_code',new.service_code,
        'verified_by',new.verified_by,'verified_at',new.verified_at,
        'rejection_reason',new.rejection_reason,'inscription_id',new.inscription_id,
        'diagnostic_request_id',new.diagnostic_request_id,'service_request_id',new.service_request_id);
    elsif tg_table_name = 'inscriptions' then
      v_old := jsonb_build_object('id',old.id,'formation',old.formation,'status',old.status,
        'tuition_due',old.tuition_due,'registration_fee',old.registration_fee,
        'approved_by',old.approved_by,'approved_at',old.approved_at);
      v_new := jsonb_build_object('id',new.id,'formation',new.formation,'status',new.status,
        'tuition_due',new.tuition_due,'registration_fee',new.registration_fee,
        'approved_by',new.approved_by,'approved_at',new.approved_at);
    elsif tg_table_name = 'diagnostic_requests' then
      v_old := jsonb_build_object('id',old.id,'payment_status',old.payment_status,
        'request_status',old.request_status,'deliverable_status',old.deliverable_status,
        'payment_verified_at',old.payment_verified_at,'delivered_at',old.delivered_at,
        'delivered_by',old.delivered_by);
      v_new := jsonb_build_object('id',new.id,'payment_status',new.payment_status,
        'request_status',new.request_status,'deliverable_status',new.deliverable_status,
        'payment_verified_at',new.payment_verified_at,'delivered_at',new.delivered_at,
        'delivered_by',new.delivered_by);
    elsif tg_table_name = 'candidate_service_requests' then
      v_old := jsonb_build_object('id',old.id,'service_type',old.service_type,
        'request_status',old.request_status,'payment_status',old.payment_status,
        'deliverable_status',old.deliverable_status,'delivered_at',old.delivered_at,
        'delivered_by',old.delivered_by);
      v_new := jsonb_build_object('id',new.id,'service_type',new.service_type,
        'request_status',new.request_status,'payment_status',new.payment_status,
        'deliverable_status',new.deliverable_status,'delivered_at',new.delivered_at,
        'delivered_by',new.delivered_by);
    else
      v_old := to_jsonb(old);
      v_new := to_jsonb(new);
    end if;
    v_id := coalesce(v_new ->> 'id',v_new ->> 'user_id');
  else
    if tg_table_name = 'payments' then
      v_old := jsonb_build_object('id',old.id,'amount',old.amount,'status',old.status,
        'payment_type',old.payment_type,'service_code',old.service_code,
        'verified_by',old.verified_by,'verified_at',old.verified_at,
        'rejection_reason',old.rejection_reason,'inscription_id',old.inscription_id,
        'diagnostic_request_id',old.diagnostic_request_id,'service_request_id',old.service_request_id);
    elsif tg_table_name = 'inscriptions' then
      v_old := jsonb_build_object('id',old.id,'formation',old.formation,'status',old.status,
        'tuition_due',old.tuition_due,'registration_fee',old.registration_fee,
        'approved_by',old.approved_by,'approved_at',old.approved_at);
    elsif tg_table_name = 'diagnostic_requests' then
      v_old := jsonb_build_object('id',old.id,'payment_status',old.payment_status,
        'request_status',old.request_status,'deliverable_status',old.deliverable_status,
        'payment_verified_at',old.payment_verified_at,'delivered_at',old.delivered_at,
        'delivered_by',old.delivered_by);
    elsif tg_table_name = 'candidate_service_requests' then
      v_old := jsonb_build_object('id',old.id,'service_type',old.service_type,
        'request_status',old.request_status,'payment_status',old.payment_status,
        'deliverable_status',old.deliverable_status,'delivered_at',old.delivered_at,
        'delivered_by',old.delivered_by);
    else
      v_old := to_jsonb(old);
    end if;
    v_new := null;
    v_id := coalesce(v_old ->> 'id',v_old ->> 'user_id');
  end if;

  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values(tg_table_name,coalesce(v_id,'unknown'),tg_op,v_actor,v_old,v_new);

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$function$;
revoke all on function public.write_admin_audit_log() from public,anon,authenticated;
drop trigger if exists payments_atomic_admin_audit on public.payments;
drop trigger if exists payments_audit_log on public.payments;
create trigger payments_audit_log after insert or update or delete on public.payments for each row execute function public.write_admin_audit_log();
drop trigger if exists inscriptions_atomic_admin_audit on public.inscriptions;
drop trigger if exists inscriptions_audit_log on public.inscriptions;
create trigger inscriptions_audit_log after insert or update or delete on public.inscriptions for each row execute function public.write_admin_audit_log();
drop trigger if exists diagnostic_requests_atomic_admin_audit on public.diagnostic_requests;
drop trigger if exists diagnostic_requests_audit_log on public.diagnostic_requests;
create trigger diagnostic_requests_audit_log after insert or update or delete on public.diagnostic_requests for each row execute function public.write_admin_audit_log();
drop trigger if exists candidate_service_requests_atomic_admin_audit on public.candidate_service_requests;
drop trigger if exists candidate_service_requests_audit_log on public.candidate_service_requests;
create trigger candidate_service_requests_audit_log after insert or update or delete on public.candidate_service_requests for each row execute function public.write_admin_audit_log();
drop trigger if exists profiles_atomic_admin_audit on public.profiles;
drop trigger if exists profiles_audit_log on public.profiles;
create trigger profiles_audit_log after insert or update or delete on public.profiles for each row execute function public.write_admin_audit_log();

-- NEXT VERIFIED MIGRATION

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

-- NEXT VERIFIED MIGRATION

create unique index if not exists payments_reference_nonblank_unique
on public.payments(reference)
where reference is not null and btrim(reference)<>'';

create table if not exists public.premium_product_documents (
  service_code text not null check (service_code in ('coffre_fort','guides_premium')),
  document_id uuid not null references public.documents(id) on delete cascade,
  active boolean not null default true,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (service_code,document_id)
);
alter table public.premium_product_documents enable row level security;
revoke all on public.premium_product_documents from public,anon,authenticated;
grant select,insert,update,delete on public.premium_product_documents to service_role;

create table if not exists public.premium_access_payment_links (
  payment_id uuid not null references public.payments(id) on delete restrict,
  user_id uuid not null references public.profiles(id) on delete cascade,
  document_id uuid not null references public.documents(id) on delete cascade,
  service_code text not null check (service_code in ('coffre_fort','guides_premium')),
  granted_by uuid not null references public.profiles(id),
  granted_at timestamptz not null default now(),
  primary key (payment_id,document_id)
);
alter table public.premium_access_payment_links enable row level security;
revoke all on public.premium_access_payment_links from public,anon,authenticated;
grant select,insert,update,delete on public.premium_access_payment_links to service_role;

-- NEXT VERIFIED MIGRATION

-- Validate the human administrator in the Edge Function, then bind the actor for atomic SQL audit.
-- This internal RPC is callable only by service_role; p_admin_id is checked against the finance role registry.
begin;
CREATE OR REPLACE FUNCTION private.admin_verify_payment_internal(p_payment_id uuid, p_decision text, p_reason text, p_admin_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_actor uuid := p_admin_id;
  v_role text;
  v_payment public.payments%rowtype;
  v_inscription public.inscriptions%rowtype;
  v_diag public.diagnostic_requests%rowtype;
  v_service public.candidate_service_requests%rowtype;
  v_confirmed numeric := 0;
  v_expected_service text;
  v_user_email text;
  v_now timestamptz := clock_timestamp();
  v_diag_old jsonb;
  v_service_old jsonb;
begin
  if v_actor is null or not public.has_finance_agent_access(v_actor) then
    raise exception 'admin_role_required' using errcode='42501';
  end if;
  perform set_config('app.audit_actor', v_actor::text, true);
  if p_decision not in ('confirmed','rejected') then
    raise exception 'invalid_payment_decision' using errcode='22023';
  end if;
  if p_decision='rejected' and char_length(btrim(coalesce(p_reason,'')))<3 then
    raise exception 'payment_rejection_reason_required' using errcode='22023';
  end if;

  select p.* into v_payment from public.payments p where p.id=p_payment_id for update;
  if not found then raise exception 'payment_not_found' using errcode='P0002'; end if;
  if v_payment.status <> 'pending' then
    raise exception 'payment_already_decided' using errcode='P0001';
  end if;

  select lower(u.email) into v_user_email from auth.users u where u.id=v_payment.user_id;
  if v_user_email is null then raise exception 'payment_owner_email_missing' using errcode='55000'; end if;

  if p_decision='rejected' and v_payment.diagnostic_request_id is not null then
    select d.* into v_diag from public.diagnostic_requests d
    where d.id=v_payment.diagnostic_request_id and d.user_id=v_payment.user_id for update;
    if not found or v_diag.payment_status not in ('pending','rejected')
       or v_payment.amount <> v_diag.service_amount then
      raise exception 'diagnostic_payment_mismatch' using errcode='55000';
    end if;
    v_diag_old := jsonb_build_object('payment_status',v_diag.payment_status,
      'payment_verified_at',v_diag.payment_verified_at,'request_status',v_diag.request_status);
  end if;
  if p_decision='rejected' and v_payment.service_request_id is not null then
    v_expected_service := case v_payment.service_code
      when 'plan_cadenas' then 'plan_cadenas'
      when 'moteur_urgence' then 'moteur_urgence'
      when 'coffre_fort' then 'coffre_fort'
      when 'guides_premium' then 'premium_guide'
      else null end;
    select s.* into v_service from public.candidate_service_requests s
    where s.id=v_payment.service_request_id and lower(s.email)=v_user_email
      and s.service_type=v_expected_service for update;
    if not found or v_service.payment_status not in ('pending','rejected')
       or v_payment.amount <> v_service.expected_amount then
      raise exception 'service_payment_mismatch' using errcode='55000';
    end if;
    v_service_old := jsonb_build_object('payment_status',v_service.payment_status,
      'request_status',v_service.request_status,'service_type',v_service.service_type);
  end if;

  if p_decision='confirmed' then
    if v_payment.payment_type='tuition' then
      if v_payment.service_code is distinct from 'scolarite' then
        raise exception 'tuition_service_code_mismatch' using errcode='55000';
      end if;
      if v_payment.inscription_id is null then
        raise exception 'tuition_inscription_link_required' using errcode='55000';
      end if;
      select i.* into v_inscription from public.inscriptions i
      where i.id=v_payment.inscription_id and i.user_id=v_payment.user_id
      for update;
      if not found or v_inscription.status <> 'approved' or v_inscription.tuition_due is null then
        raise exception 'tuition_inscription_not_approved' using errcode='55000';
      end if;
      select coalesce(sum(p.amount),0) into v_confirmed
      from public.payments p
      where p.inscription_id=v_inscription.id and p.user_id=v_payment.user_id
        and p.payment_type='tuition' and p.status='confirmed'
        and p.verified_at is not null and p.id<>p_payment_id;
      if v_confirmed + v_payment.amount > v_inscription.tuition_due then
        raise exception 'tuition_overpayment' using errcode='23514';
      end if;
    elsif v_payment.payment_type='inscription' then
      if v_payment.service_code is distinct from 'inscription' then
        raise exception 'registration_service_code_mismatch' using errcode='55000';
      end if;
      if v_payment.inscription_id is null then
        raise exception 'registration_inscription_link_required' using errcode='55000';
      end if;
      select i.* into v_inscription from public.inscriptions i
      where i.id=v_payment.inscription_id and i.user_id=v_payment.user_id
      for update;
      if not found or v_inscription.registration_fee is null
         or v_payment.amount <> v_inscription.registration_fee then
        raise exception 'registration_amount_mismatch' using errcode='55000';
      end if;
      select coalesce(sum(p.amount),0) into v_confirmed
      from public.payments p
      where p.inscription_id=v_inscription.id and p.user_id=v_payment.user_id
        and p.payment_type='inscription' and p.status='confirmed'
        and p.verified_at is not null and p.id<>p_payment_id;
      if v_confirmed + v_payment.amount > v_inscription.registration_fee then
        raise exception 'registration_overpayment' using errcode='23514';
      end if;
    elsif v_payment.payment_type='auscultation' then
      if v_payment.service_code is distinct from 'auscultation' then
        raise exception 'diagnostic_service_code_mismatch' using errcode='55000';
      end if;
      if v_payment.diagnostic_request_id is null then
        raise exception 'diagnostic_request_link_required' using errcode='55000';
      end if;
      select d.* into v_diag from public.diagnostic_requests d
      where d.id=v_payment.diagnostic_request_id and d.user_id=v_payment.user_id
      for update;
      if not found or v_diag.payment_status not in ('pending','rejected')
         or v_payment.amount <> v_diag.service_amount then
        raise exception 'diagnostic_payment_mismatch' using errcode='55000';
      end if;
      v_diag_old := jsonb_build_object('payment_status',v_diag.payment_status,
        'payment_verified_at',v_diag.payment_verified_at,'request_status',v_diag.request_status);
    else
      v_expected_service := case v_payment.service_code
        when 'plan_cadenas' then 'plan_cadenas'
        when 'moteur_urgence' then 'moteur_urgence'
        when 'coffre_fort' then 'coffre_fort'
        when 'guides_premium' then 'premium_guide'
        else null end;
      if v_expected_service is null or v_payment.service_request_id is null then
        raise exception 'service_payment_link_required' using errcode='55000';
      end if;
      select s.* into v_service from public.candidate_service_requests s
      where s.id=v_payment.service_request_id
        and lower(s.email)=v_user_email
        and s.service_type=v_expected_service
      for update;
      if not found or v_service.payment_status not in ('pending','rejected')
         or v_payment.amount <> v_service.expected_amount then
        raise exception 'service_payment_mismatch' using errcode='55000';
      end if;
      v_service_old := jsonb_build_object('payment_status',v_service.payment_status,
        'request_status',v_service.request_status,'service_type',v_service.service_type);
      if v_payment.payment_type in ('coffre_fort','guides_premium') then
        if v_payment.service_code is distinct from v_payment.payment_type
           or (v_payment.payment_type='coffre_fort' and v_payment.amount<>1000)
           or (v_payment.payment_type='guides_premium' and v_payment.amount<>5000) then
          raise exception 'premium_payment_mismatch' using errcode='55000';
        end if;
      elsif v_payment.payment_type <> 'other' then
        raise exception 'unsupported_payment_type' using errcode='22023';
      end if;
    end if;
  end if;

  update public.payments
  set status=p_decision,
      confirmed_at=case when p_decision='confirmed' then v_now else null end,
      rejection_reason=case when p_decision='rejected' then left(btrim(p_reason),500) else null end
  where id=p_payment_id
  returning * into v_payment;
  -- set_payment_verification() trigger stamps verified_by and verified_at;
  -- payments_audit_log trigger records the minimal old/new payment snapshot.

  if v_payment.diagnostic_request_id is not null then
    update public.diagnostic_requests
    set payment_status=p_decision,
        payment_verified_by=v_actor,
        payment_verified_at=v_now,
        payment_rejection_reason=case when p_decision='rejected' then left(btrim(p_reason),500) else null end,
        updated_at=v_now
    where id=v_payment.diagnostic_request_id and user_id=v_payment.user_id;
    if not found then raise exception 'diagnostic_payment_link_lost' using errcode='55000'; end if;
    insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
    values('diagnostic_requests',v_payment.diagnostic_request_id::text,'payment_'||p_decision,v_actor,
      v_diag_old,
      jsonb_build_object('payment_status',p_decision,'payment_verified_at',v_now));
  end if;

  if v_payment.service_request_id is not null then
    update public.candidate_service_requests
    set payment_status=p_decision,updated_at=v_now
    where id=v_payment.service_request_id and lower(email)=v_user_email;
    if not found then raise exception 'service_payment_link_lost' using errcode='55000'; end if;
    insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
    values('candidate_service_requests',v_payment.service_request_id::text,'payment_'||p_decision,v_actor,
      v_service_old,
      jsonb_build_object('payment_status',p_decision));
  end if;

  return jsonb_build_object('ok',true,'payment_id',p_payment_id,'status',p_decision,
    'verified_by',v_actor,'verified_at',v_payment.verified_at,
    'rejection_reason',case when p_decision='rejected' then left(btrim(p_reason),500) else null end);
end;
$function$;

revoke all on function private.admin_verify_payment_internal(uuid,text,text,uuid) from public, anon, authenticated;
grant execute on function private.admin_verify_payment_internal(uuid,text,text,uuid) to service_role;
commit;
