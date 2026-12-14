-- Official PRODUCTION compatibility repair for candidate payment submissions.
-- Additive and idempotent; preserves existing candidate and payment records.

alter table public.diagnostic_requests
  add column if not exists email text;

alter table public.diagnostic_requests
  alter column phone drop not null;

alter table public.payments drop constraint if exists payments_method_check;
alter table public.payments
  add constraint payments_method_check
  check (method = any (array['wave','orange_money','mtn_momo','other','manual']::text[]));

alter table public.payments drop constraint if exists payments_payment_type_check;
alter table public.payments
  add constraint payments_payment_type_check
  check (payment_type = any (array['inscription','tuition','other','auscultation','coffre_fort','guides_premium']::text[]));

create or replace function public.admin_verify_payment(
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
  v_now timestamptz := clock_timestamp();
begin
  if v_actor is null or p_admin_id is distinct from v_actor then
    raise exception 'admin_session_required' using errcode = '42501';
  end if;
  select pr.role into v_role from public.profiles pr where pr.id = v_actor;
  if v_role not in ('admin','finance_agent') then
    raise exception 'admin_role_required' using errcode = '42501';
  end if;
  if p_decision not in ('confirmed','rejected') then
    raise exception 'invalid_payment_decision' using errcode = '22023';
  end if;
  if p_decision = 'rejected' and char_length(btrim(coalesce(p_reason,''))) < 3 then
    raise exception 'payment_rejection_reason_required' using errcode = '22023';
  end if;
  select p.* into v_payment from public.payments p where p.id = p_payment_id for update;
  if not found then raise exception 'payment_not_found' using errcode = 'P0002'; end if;
  if v_payment.status <> 'pending' then raise exception 'payment_already_decided' using errcode = 'P0001'; end if;

  update public.payments set status = p_decision where id = p_payment_id;

  if v_payment.diagnostic_request_id is not null then
    update public.diagnostic_requests
    set payment_status = p_decision,
        payment_verified_by = v_actor,
        payment_verified_at = v_now,
        payment_rejection_reason = case when p_decision = 'rejected' then left(btrim(p_reason),500) else null end,
        updated_at = v_now
    where id = v_payment.diagnostic_request_id and user_id = v_payment.user_id;
  end if;

  if v_payment.service_request_id is not null then
    update public.candidate_service_requests
    set payment_status = p_decision, updated_at = v_now
    where id = v_payment.service_request_id
      and email = (select lower(u.email) from auth.users u where u.id = v_payment.user_id);
  end if;

  return jsonb_build_object('ok',true,'payment_id',p_payment_id,'status',p_decision,'verified_by',v_actor,'verified_at',v_now);
end;
$function$;

revoke all on function public.admin_verify_payment(uuid,text,text,uuid) from public, anon;
grant execute on function public.admin_verify_payment(uuid,text,text,uuid) to authenticated;
