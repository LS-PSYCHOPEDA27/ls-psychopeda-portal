begin;
alter table public.payments add column if not exists rejection_reason text;
grant usage on schema private to service_role;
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
create or replace function public.admin_verify_payment(
  p_payment_id uuid,p_decision text,p_reason text,p_admin_id uuid
)
returns jsonb language plpgsql security definer set search_path=''
as $wrapper$
declare v_role text;
begin
  if p_admin_id is null then
    raise exception 'admin_role_required' using errcode='42501';
  end if;
  select pr.role into v_role from public.profiles pr where pr.id=p_admin_id;
  if v_role is null or v_role not in ('admin','finance_agent') then
    raise exception 'admin_role_required' using errcode='42501';
  end if;
  perform set_config('request.jwt.claim.sub',p_admin_id::text,true);
  return private.admin_verify_payment_internal(p_payment_id,p_decision,p_reason,p_admin_id);
end;
$wrapper$;
revoke all on function public.admin_verify_payment(uuid,text,text,uuid) from public,anon,authenticated;
grant execute on function public.admin_verify_payment(uuid,text,text,uuid) to service_role;
revoke all on function private.admin_verify_payment_internal(uuid,text,text,uuid) from public,anon,authenticated;
grant execute on function private.admin_verify_payment_internal(uuid,text,text,uuid) to service_role;
commit;