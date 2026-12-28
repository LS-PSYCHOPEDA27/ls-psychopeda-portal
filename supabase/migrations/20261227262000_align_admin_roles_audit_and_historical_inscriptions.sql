-- LS-PSYCHOPEDA: close admin-role, audit-trigger and historical-inscription gaps.
-- Apply only after 20261227260000_align_test_security_compatibility.sql.
-- No candidate, payment, inscription or content rows are inserted or updated by this migration.
begin;

do $preflight$
begin
  if to_regprocedure('private.has_profile_role(uuid,text)') is null then
    raise exception 'missing private.has_profile_role; apply compatibility migration first';
  end if;
  if to_regprocedure('private.admin_update_candidate_inscription_internal(uuid,text,text,integer,integer,uuid)') is null then
    raise exception 'missing private.admin_update_candidate_inscription_internal';
  end if;
  if to_regprocedure('private.stamp_payment_verification()') is null then
    raise exception 'missing private.stamp_payment_verification';
  end if;
end;
$preflight$;

-- Align every administrative RPC that still checks only profiles.role.
-- This is deliberately limited to admin_* routines and fails closed on unknown patterns.
do $admin_roles$
declare r record; v_def text; v_new text;
begin
  for r in
    select p.oid, n.nspname, p.proname
    from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname in ('public','private')
      and p.proname like 'admin_%'
  loop
    v_def := pg_get_functiondef(r.oid);
    v_new := regexp_replace(
      v_def,
      'not exists[[:space:]]*\([[:space:]]*select 1 from public\.profiles([[:space:]]+[a-zA-Z_][a-zA-Z_0-9]*)?[[:space:]]+where[[:space:]]+([a-zA-Z_][a-zA-Z_0-9]*\.)?id[[:space:]]*=[[:space:]]*p_admin_id[[:space:]]+and[[:space:]]+([a-zA-Z_][a-zA-Z_0-9]*\.)?role[[:space:]]*=[[:space:]]*''admin''[[:space:]]*\)',
      'not private.has_profile_role(p_admin_id,''admin'')',
      'gi'
    );
    v_new := replace(v_new, 'and pr.role=''candidate''', 'and private.has_profile_role(pr.id,''candidate'')');
    v_new := replace(v_new, 'and pr.role = ''candidate''', 'and private.has_profile_role(pr.id,''candidate'')');
    if v_new <> v_def then
      execute v_new;
    end if;
  end loop;

  -- Fail closed if a known direct p_admin_id/admin check remains in any admin RPC.
  for r in
    select p.oid, n.nspname, p.proname
    from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname in ('public','private') and p.proname like 'admin_%'
      and pg_get_functiondef(p.oid) ~* 'p_admin_id[^;]{0,240}role[[:space:]]*=[[:space:]]*''admin'''
  loop
    raise exception 'unpatched administrative role check remains in %.%', r.nspname, r.proname;
  end loop;
end;
$admin_roles$;

-- Use the same central role helper in the payment-stamp trigger as in the RPC.
create or replace function private.stamp_payment_verification()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := coalesce(auth.uid(), nullif(current_setting('app.audit_actor', true), '')::uuid);
begin
  if old.status = 'pending' and new.status in ('confirmed', 'rejected') then
    if v_actor is null then
      raise exception 'payment_decision_actor_required' using errcode = '42501';
    end if;
    if not (private.has_profile_role(v_actor, 'admin')
         or private.has_profile_role(v_actor, 'finance_agent')) then
      raise exception 'payment_decision_role_required' using errcode = '42501';
    end if;
    new.verified_by := v_actor;
    new.verified_at := clock_timestamp();
    if new.status = 'confirmed' then
      new.confirmed_at := coalesce(new.confirmed_at, new.verified_at);
      new.rejection_reason := null;
    else
      new.confirmed_at := null;
      if char_length(btrim(coalesce(new.rejection_reason, ''))) < 3 then
        raise exception 'payment_rejection_reason_required' using errcode = '22023';
      end if;
    end if;
  elsif old.status in ('confirmed', 'rejected') and new.status is distinct from old.status then
    raise exception 'payment_decision_is_immutable' using errcode = '55000';
  end if;
  return new;
end;
$function$;
revoke all on function private.stamp_payment_verification() from public, anon, authenticated;
-- Retire the obsolete private verifier when present; the service-only internal RPC is canonical.
do $legacy_payment_rpc$
begin
  if to_regprocedure('private.admin_verify_payment(uuid,text,text)') is not null then
    revoke all on function private.admin_verify_payment(uuid,text,text) from public, anon, authenticated;
    grant execute on function private.admin_verify_payment(uuid,text,text) to service_role;
  end if;
end;
$legacy_payment_rpc$;

-- Approval must be backed by a verified registration payment linked to this
-- exact dossier. Unlinked historical dossiers do not receive a generated account code.
create or replace function public.assign_candidate_code_on_approval()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_code text;
  v_paid numeric := 0;
begin
  if new.status = 'approved' and old.status is distinct from 'approved' then
    select coalesce(sum(p.amount), 0) into v_paid
    from public.payments p
    where p.inscription_id = new.id
      and (new.user_id is null or p.user_id = new.user_id)
      and p.payment_type = 'inscription'
      and p.status = 'confirmed'
      and p.verified_at is not null;

    if v_paid < coalesce(new.registration_fee, 2000) then
      raise exception 'Validation impossible : frais d’inscription confirmés et vérifiés requis pour ce dossier.'
        using errcode = '55000';
    end if;

    if new.user_id is not null then
      if to_regclass('public.lsp27_candidate_number_seq') is null then
        raise exception 'candidate_code_sequence_missing' using errcode = '55000';
      end if;
      update public.profiles
      set candidate_code = coalesce(
        candidate_code,
        'LSP27-' || lpad(nextval('public.lsp27_candidate_number_seq')::text, 4, '0')
      )
      where id = new.user_id
      returning candidate_code into v_code;
    end if;
  end if;
  return new;
end;
$function$;

drop trigger if exists inscriptions_assign_candidate_code on public.inscriptions;
create trigger inscriptions_assign_candidate_code
before update of status on public.inscriptions
for each row execute function public.assign_candidate_code_on_approval();

-- Keep the RPC approval check bound to this inscription, while allowing an
-- unlinked historical dossier to match only a payment explicitly linked to its ID.
do $inscription_rpc$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef(
    'private.admin_update_candidate_inscription_internal(uuid,text,text,integer,integer,uuid)'::regprocedure
  );
  v_new := replace(
    v_def,
    'and p.user_id=v_old.user_id',
    'and (v_old.user_id is null or p.user_id=v_old.user_id)'
  );
  v_new := replace(
    v_new,
    'and p.user_id = v_old.user_id',
    'and (v_old.user_id is null or p.user_id = v_old.user_id)'
  );
  if v_new = v_def and position('v_old.user_id is null or p.user_id' in v_def) = 0 then
    raise exception 'inscription approval source drift; manual review required';
  end if;
  if v_new <> v_def then execute v_new; end if;
end;
$inscription_rpc$;

-- Privacy-minimized audit writer. Profiles never serialize email, phone,
-- display name, tokens or other unrestricted profile fields.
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
  v_actor uuid := coalesce(auth.uid(), nullif(current_setting('app.audit_actor', true), '')::uuid);
begin
  if tg_table_name = 'payments' then
    if tg_op <> 'INSERT' then
      v_old := jsonb_build_object('id',old.id,'amount',old.amount,'status',old.status,
        'payment_type',old.payment_type,'service_code',old.service_code,'verified_by',old.verified_by,
        'verified_at',old.verified_at,'rejection_reason',old.rejection_reason,
        'inscription_id',old.inscription_id,'diagnostic_request_id',old.diagnostic_request_id,
        'service_request_id',old.service_request_id);
    end if;
    if tg_op <> 'DELETE' then
      v_new := jsonb_build_object('id',new.id,'amount',new.amount,'status',new.status,
        'payment_type',new.payment_type,'service_code',new.service_code,'verified_by',new.verified_by,
        'verified_at',new.verified_at,'rejection_reason',new.rejection_reason,
        'inscription_id',new.inscription_id,'diagnostic_request_id',new.diagnostic_request_id,
        'service_request_id',new.service_request_id);
    end if;
  elsif tg_table_name = 'inscriptions' then
    if tg_op <> 'INSERT' then
      v_old := jsonb_build_object('id',old.id,'formation',old.formation,'status',old.status,
        'tuition_due',old.tuition_due,'registration_fee',old.registration_fee,
        'approved_by',old.approved_by,'approved_at',old.approved_at,'user_id',old.user_id);
    end if;
    if tg_op <> 'DELETE' then
      v_new := jsonb_build_object('id',new.id,'formation',new.formation,'status',new.status,
        'tuition_due',new.tuition_due,'registration_fee',new.registration_fee,
        'approved_by',new.approved_by,'approved_at',new.approved_at,'user_id',new.user_id);
    end if;
  elsif tg_table_name = 'diagnostic_requests' then
    if tg_op <> 'INSERT' then
      v_old := jsonb_build_object('id',old.id,'payment_status',old.payment_status,
        'request_status',old.request_status,'deliverable_status',old.deliverable_status,
        'payment_verified_at',old.payment_verified_at,'delivered_at',old.delivered_at,
        'delivered_by',old.delivered_by);
    end if;
    if tg_op <> 'DELETE' then
      v_new := jsonb_build_object('id',new.id,'payment_status',new.payment_status,
        'request_status',new.request_status,'deliverable_status',new.deliverable_status,
        'payment_verified_at',new.payment_verified_at,'delivered_at',new.delivered_at,
        'delivered_by',new.delivered_by);
    end if;
  elsif tg_table_name = 'candidate_service_requests' then
    if tg_op <> 'INSERT' then
      v_old := jsonb_build_object('id',old.id,'service_type',old.service_type,
        'request_status',old.request_status,'payment_status',old.payment_status,
        'deliverable_status',old.deliverable_status,'delivered_at',old.delivered_at,
        'delivered_by',old.delivered_by);
    end if;
    if tg_op <> 'DELETE' then
      v_new := jsonb_build_object('id',new.id,'service_type',new.service_type,
        'request_status',new.request_status,'payment_status',new.payment_status,
        'deliverable_status',new.deliverable_status,'delivered_at',new.delivered_at,
        'delivered_by',new.delivered_by);
    end if;
  elsif tg_table_name = 'profiles' then
    if tg_op <> 'INSERT' then
      v_old := jsonb_build_object('id',old.id,'role',old.role,
        'roles',to_jsonb(old)->'roles','access_mode',old.access_mode,
        'candidate_code',old.candidate_code,
        'tuition_threshold_reached_at',old.tuition_threshold_reached_at,
        'tuition_balance_due_at',to_jsonb(old)->'tuition_balance_due_at');
    end if;
    if tg_op <> 'DELETE' then
      v_new := jsonb_build_object('id',new.id,'role',new.role,
        'roles',to_jsonb(new)->'roles','access_mode',new.access_mode,
        'candidate_code',new.candidate_code,
        'tuition_threshold_reached_at',new.tuition_threshold_reached_at,
        'tuition_balance_due_at',to_jsonb(new)->'tuition_balance_due_at');
    end if;
  else
    raise exception 'unsupported_admin_audit_table: %', tg_table_name;
  end if;

  if tg_op = 'INSERT' then
    v_id := v_new ->> 'id';
  elsif tg_op = 'DELETE' then
    v_id := coalesce(v_old ->> 'id', v_old ->> 'user_id');
  else
    v_id := coalesce(v_new ->> 'id', v_new ->> 'user_id');
  end if;

  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values(tg_table_name,coalesce(v_id,'unknown'),tg_op,v_actor,v_old,v_new);

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$function$;
revoke all on function public.write_admin_audit_log() from public, anon, authenticated;

-- Exactly one audit trigger per protected table. Replace either historical
-- naming convention, preserving all existing audit rows.
drop trigger if exists payments_atomic_admin_audit on public.payments;
drop trigger if exists payments_audit_log on public.payments;
create trigger payments_audit_log after insert or update or delete on public.payments
for each row execute function public.write_admin_audit_log();

drop trigger if exists inscriptions_atomic_admin_audit on public.inscriptions;
drop trigger if exists inscriptions_audit_log on public.inscriptions;
create trigger inscriptions_audit_log after insert or update or delete on public.inscriptions
for each row execute function public.write_admin_audit_log();

drop trigger if exists diagnostic_requests_atomic_admin_audit on public.diagnostic_requests;
drop trigger if exists diagnostic_requests_audit_log on public.diagnostic_requests;
create trigger diagnostic_requests_audit_log after insert or update or delete on public.diagnostic_requests
for each row execute function public.write_admin_audit_log();

drop trigger if exists candidate_service_requests_atomic_admin_audit on public.candidate_service_requests;
drop trigger if exists candidate_service_requests_audit_log on public.candidate_service_requests;
create trigger candidate_service_requests_audit_log after insert or update or delete on public.candidate_service_requests
for each row execute function public.write_admin_audit_log();

drop trigger if exists profiles_atomic_admin_audit on public.profiles;
drop trigger if exists profiles_audit_log on public.profiles;
create trigger profiles_audit_log after insert or update or delete on public.profiles
for each row execute function public.write_admin_audit_log();

commit;
