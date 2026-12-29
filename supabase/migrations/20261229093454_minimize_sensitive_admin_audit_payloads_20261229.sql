begin;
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
commit;