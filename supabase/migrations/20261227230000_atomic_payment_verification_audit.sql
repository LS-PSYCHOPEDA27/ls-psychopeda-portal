-- LS-PSYCHOPEDA: enforce verified payment stamps and atomic audit triggers.
-- TEST first. This migration is intentionally additive and does not touch payment rows.

begin;

create or replace function private.stamp_payment_verification()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := coalesce(auth.uid(), nullif(current_setting('app.audit_actor', true), '')::uuid);
  v_role text;
begin
  if old.status = 'pending' and new.status in ('confirmed', 'rejected') then
    if v_actor is null then
      raise exception 'payment_decision_actor_required' using errcode = '42501';
    end if;
    select pr.role into v_role
    from public.profiles pr
    where pr.id = v_actor;
    if v_role is null or v_role not in ('admin', 'finance_agent') then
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

drop trigger if exists payments_stamp_verification on public.payments;
create trigger payments_stamp_verification
before update of status on public.payments
for each row execute function private.stamp_payment_verification();

-- The audit writer is deliberately attached only to tables for which it has
-- privacy-minimized snapshots. Trigger failures abort the business transaction.
drop trigger if exists payments_atomic_admin_audit on public.payments;
create trigger payments_atomic_admin_audit
after insert or update or delete on public.payments
for each row execute function public.write_admin_audit_log();

drop trigger if exists inscriptions_atomic_admin_audit on public.inscriptions;
create trigger inscriptions_atomic_admin_audit
after insert or update or delete on public.inscriptions
for each row execute function public.write_admin_audit_log();

drop trigger if exists diagnostic_requests_atomic_admin_audit on public.diagnostic_requests;
create trigger diagnostic_requests_atomic_admin_audit
after insert or update or delete on public.diagnostic_requests
for each row execute function public.write_admin_audit_log();

drop trigger if exists candidate_service_requests_atomic_admin_audit on public.candidate_service_requests;
create trigger candidate_service_requests_atomic_admin_audit
after insert or update or delete on public.candidate_service_requests
for each row execute function public.write_admin_audit_log();

commit;
