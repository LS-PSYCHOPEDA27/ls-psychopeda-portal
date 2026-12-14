begin;

create or replace function public.set_payment_verification()
returns trigger language plpgsql set search_path = ''
as $function$
begin
  if new.status is distinct from old.status then
    if not ((select private.is_admin()) or (select private.is_finance_agent())) then
      raise exception 'Action réservée à l’administration ou à l’équipe financière.';
    end if;
    if new.status in ('confirmed','rejected') then
      new.verified_by := (select auth.uid());
      new.verified_at := now();
    else
      raise exception 'Un paiement vérifié ne peut pas être remis en attente.';
    end if;
  end if;
  return new;
end;
$function$;

create or replace function public.protect_payment_finance_update()
returns trigger language plpgsql security definer set search_path = ''
as $function$
begin
  if (select private.is_admin()) then return new; end if;
  if not (select private.is_finance_agent()) then
    raise exception 'Action réservée à l’équipe financière.';
  end if;
  if new.user_id is distinct from old.user_id
    or new.amount is distinct from old.amount
    or new.method is distinct from old.method
    or new.reference is distinct from old.reference
    or new.payment_type is distinct from old.payment_type
    or new.proof_path is distinct from old.proof_path
    or new.submitted_at is distinct from old.submitted_at
    or new.created_at is distinct from old.created_at then
    raise exception 'L’agent financier ne peut pas modifier les données initiales du paiement.';
  end if;
  if new.status not in ('confirmed','rejected')
    or new.verified_by is distinct from (select auth.uid())
    or new.verified_at is null then
    raise exception 'Une vérification financière complète est obligatoire.';
  end if;
  return new;
end;
$function$;

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('ls-payment-proofs','ls-payment-proofs',false,5242880,array['application/pdf','image/jpeg','image/png'])
on conflict (id) do update set public=false,file_size_limit=5242880,allowed_mime_types=array['application/pdf','image/jpeg','image/png'];

drop policy if exists ls_payment_proofs_candidate_insert on storage.objects;
create policy ls_payment_proofs_candidate_insert on storage.objects for insert to authenticated
with check (bucket_id='ls-payment-proofs' and (storage.foldername(name))[1]=(select auth.uid())::text);

drop policy if exists ls_payment_proofs_authorized_read on storage.objects;
create policy ls_payment_proofs_authorized_read on storage.objects for select to authenticated
using (bucket_id='ls-payment-proofs' and ((storage.foldername(name))[1]=(select auth.uid())::text or (select private.is_admin()) or (select private.is_finance_agent())));

drop policy if exists payments_insert_pending_self on public.payments;
create policy payments_insert_pending_self on public.payments for insert to authenticated
with check (user_id=(select auth.uid()) and status='pending' and verified_by is null and verified_at is null and proof_path is not null and proof_path like ((select auth.uid())::text || '/%') and (payment_type <> 'inscription' or amount=2000));

alter table public.profiles
  add column if not exists access_mode text not null default 'active',
  add column if not exists access_mode_changed_at timestamptz,
  add column if not exists access_mode_changed_by uuid references public.profiles(id),
  add column if not exists access_mode_reason text,
  add column if not exists tuition_threshold_reached_at timestamptz,
  add column if not exists tuition_balance_due_at timestamptz;

create or replace function public.protect_profile_privileged_fields()
returns trigger language plpgsql security definer set search_path = ''
as $function$
begin
  if not (select private.is_admin()) and pg_trigger_depth() <= 1 then
    if new.role is distinct from old.role then raise exception 'Modification du rôle interdite.'; end if;
    if new.candidate_code is distinct from old.candidate_code then raise exception 'Modification de l’identifiant candidat interdite.'; end if;
    if new.access_mode is distinct from old.access_mode
      or new.access_mode_changed_at is distinct from old.access_mode_changed_at
      or new.access_mode_changed_by is distinct from old.access_mode_changed_by
      or new.access_mode_reason is distinct from old.access_mode_reason
      or new.tuition_threshold_reached_at is distinct from old.tuition_threshold_reached_at
      or new.tuition_balance_due_at is distinct from old.tuition_balance_due_at then
      raise exception 'Modification des droits d’accès réservée à l’administration.';
    end if;
  end if;
  return new;
end;
$function$;

do $block$
begin
 if not exists(select 1 from pg_constraint where conname='profiles_access_mode_check' and conrelid='public.profiles'::regclass) then
  alter table public.profiles add constraint profiles_access_mode_check check(access_mode in ('active','watch')) not valid;
 end if;
end;
$block$;
alter table public.profiles validate constraint profiles_access_mode_check;

create or replace function private.get_tuition_snapshot(p_user_id uuid)
returns table(confirmed_tuition_total numeric,threshold_reached_at timestamptz,balance_due_at timestamptz)
language sql stable security definer set search_path = ''
as $function$
 with ordered_payments as (
  select p.verified_at,sum(p.amount) over(order by p.verified_at,p.id rows between unbounded preceding and current row) running_total
  from public.payments p where p.user_id=p_user_id and p.payment_type='tuition' and p.status='confirmed' and p.verified_at is not null
 ), threshold as (
  select min(verified_at) reached_at from ordered_payments where running_total>=10000
 ), total as (
  select coalesce(sum(amount),0)::numeric amount from public.payments where user_id=p_user_id and payment_type='tuition' and status='confirmed'
 )
 select total.amount,threshold.reached_at,
 case when threshold.reached_at is null then null else (date_trunc('month',threshold.reached_at)+interval '2 months'-interval '1 day')::timestamptz end
 from total cross join threshold;
$function$;
revoke all on function private.get_tuition_snapshot(uuid) from public,anon,authenticated;
grant execute on function private.get_tuition_snapshot(uuid) to service_role;

create or replace function public.refresh_candidate_tuition_access()
returns trigger language plpgsql security definer set search_path = ''
as $function$
declare v_old uuid; v_new uuid;
begin
 if tg_op<>'INSERT' then v_old:=old.user_id; end if;
 if tg_op<>'DELETE' then v_new:=new.user_id; end if;
 if v_old is not null then
  update public.profiles pr set tuition_threshold_reached_at=s.threshold_reached_at,tuition_balance_due_at=s.balance_due_at
  from private.get_tuition_snapshot(v_old) s where pr.id=v_old;
 end if;
 if v_new is not null and v_new is distinct from v_old then
  update public.profiles pr set tuition_threshold_reached_at=s.threshold_reached_at,tuition_balance_due_at=s.balance_due_at
  from private.get_tuition_snapshot(v_new) s where pr.id=v_new;
 elsif v_new is not null and v_old is null then
  update public.profiles pr set tuition_threshold_reached_at=s.threshold_reached_at,tuition_balance_due_at=s.balance_due_at
  from private.get_tuition_snapshot(v_new) s where pr.id=v_new;
 end if;
 if tg_op='DELETE' then return old; else return new; end if;
end;
$function$;
drop trigger if exists payments_refresh_candidate_tuition_access on public.payments;
create trigger payments_refresh_candidate_tuition_access after insert or update or delete on public.payments for each row execute function public.refresh_candidate_tuition_access();

create or replace function private.candidate_can_access_paid_courses()
returns boolean language sql stable security definer set search_path = ''
as $function$
 select exists(
  select 1 from public.profiles pr cross join lateral private.get_tuition_snapshot(pr.id) s
  where pr.id=(select auth.uid()) and pr.access_mode='active' and s.confirmed_tuition_total>=10000
  and exists(select 1 from public.inscriptions i where i.user_id=pr.id and i.status='approved')
 );
$function$;
revoke all on function private.candidate_can_access_paid_courses() from public,anon;
grant execute on function private.candidate_can_access_paid_courses() to authenticated,service_role;

drop policy if exists courses_read_paid_candidates_or_admin on public.courses;
create policy courses_read_paid_candidates_or_admin on public.courses for select to authenticated using((select private.is_admin()) or (is_published and (select private.candidate_can_access_paid_courses())));
drop policy if exists lessons_read_paid_candidates_or_admin on public.lessons;
create policy lessons_read_paid_candidates_or_admin on public.lessons for select to authenticated using((select private.is_admin()) or (exists(select 1 from public.courses c where c.id=lessons.course_id and c.is_published) and (select private.candidate_can_access_paid_courses())));

create or replace function public.set_candidate_access_mode(p_user_id uuid,p_mode text,p_reason text default null)
returns void language plpgsql security definer set search_path = ''
as $function$
begin
 if not (select private.is_admin()) then raise exception 'Action réservée à l’administrateur.'; end if;
 if p_mode not in ('active','watch') then raise exception 'Mode d’accès invalide.'; end if;
 update public.profiles set access_mode=p_mode,access_mode_changed_at=now(),access_mode_changed_by=(select auth.uid()),access_mode_reason=nullif(left(coalesce(p_reason,''),500),'') where id=p_user_id;
 if not found then raise exception 'Candidat introuvable.'; end if;
end;
$function$;
revoke all on function public.set_candidate_access_mode(uuid,text,text) from public,anon;
grant execute on function public.set_candidate_access_mode(uuid,text,text) to authenticated;

commit;