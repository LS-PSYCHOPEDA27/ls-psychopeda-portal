
-- Rôles métier supplémentaires. Seul un administrateur peut les attribuer.
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
check (role in ('candidate','admin','manager','trainer','finance_agent','pedagogical_manager'));

create or replace function public.is_finance_agent()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.role in ('finance_agent','admin')
  );
$function$;

create or replace function public.is_pedagogical_manager()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.role in ('pedagogical_manager','admin')
  );
$function$;

revoke execute on function public.is_finance_agent() from public, anon;
grant execute on function public.is_finance_agent() to authenticated;
revoke execute on function public.is_pedagogical_manager() from public, anon;
grant execute on function public.is_pedagogical_manager() to authenticated;

-- L'agent financier peut consulter les paiements et confirmer/rejeter,
-- mais ne peut pas réécrire les montants, le propriétaire ou la nature du paiement.
drop policy if exists payments_finance_read on public.payments;
create policy payments_finance_read on public.payments
for select to authenticated using ((select public.is_finance_agent()));

drop policy if exists payments_finance_update on public.payments;
create policy payments_finance_update on public.payments
for update to authenticated
using ((select public.is_finance_agent()))
with check (
  (select public.is_finance_agent())
  and status in ('confirmed','rejected')
  and verified_by = (select auth.uid())
  and verified_at is not null
);

create or replace function public.protect_payment_finance_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if not (select public.is_admin()) then
    if not (select public.is_finance_agent()) then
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
  end if;
  return new;
end;
$function$;

revoke execute on function public.protect_payment_finance_update() from public, anon, authenticated;
drop trigger if exists payments_protect_finance_update on public.payments;
create trigger payments_protect_finance_update
before update on public.payments
for each row execute function public.protect_payment_finance_update();

-- Le responsable pédagogique peut gérer les contenus, sans accès aux paiements.
drop policy if exists courses_pedagogical_manager on public.courses;
create policy courses_pedagogical_manager on public.courses
for all to authenticated
using ((select public.is_pedagogical_manager()))
with check ((select public.is_pedagogical_manager()));

drop policy if exists lessons_pedagogical_manager on public.lessons;
create policy lessons_pedagogical_manager on public.lessons
for all to authenticated
using ((select public.is_pedagogical_manager()))
with check ((select public.is_pedagogical_manager()));
