
-- Identifiant candidat permanent, attribué uniquement après validation officielle.
create sequence if not exists public.lsp27_candidate_number_seq start with 1;

alter table public.profiles
  add column if not exists candidate_code text;

create unique index if not exists profiles_candidate_code_unique
  on public.profiles(candidate_code)
  where candidate_code is not null;

-- Référence de justificatif et horodatage de soumission du paiement.
alter table public.payments
  add column if not exists proof_path text,
  add column if not exists submitted_at timestamptz not null default now();

-- Ajouter MTN Mobile Money à la liste des moyens acceptés.
alter table public.payments
  drop constraint if exists payments_method_check;
alter table public.payments
  add constraint payments_method_check
  check (method in ('wave','orange_money','mtn_momo','other'));

-- Journal inviolable côté candidat : seuls les administrateurs peuvent le consulter.
create table if not exists public.admin_audit_log (
  id uuid primary key default gen_random_uuid(),
  table_name text not null,
  record_id text not null,
  action text not null check (action in ('INSERT','UPDATE','DELETE')),
  actor_user_id uuid null references auth.users(id) on delete set null,
  occurred_at timestamptz not null default now(),
  old_data jsonb,
  new_data jsonb
);
alter table public.admin_audit_log enable row level security;
revoke all on public.admin_audit_log from public, anon, authenticated;
grant select on public.admin_audit_log to authenticated;
drop policy if exists admin_audit_log_admin_read on public.admin_audit_log;
create policy admin_audit_log_admin_read
on public.admin_audit_log for select to authenticated
using ((select public.is_admin()));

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
begin
  if tg_op = 'INSERT' then
    v_old := null;
    v_new := to_jsonb(new);
    v_id := v_new ->> 'id';
  elsif tg_op = 'UPDATE' then
    v_old := to_jsonb(old);
    v_new := to_jsonb(new);
    v_id := coalesce(v_new ->> 'id', v_new ->> 'user_id');
  else
    v_old := to_jsonb(old);
    v_new := null;
    v_id := coalesce(v_old ->> 'id', v_old ->> 'user_id');
  end if;

  insert into public.admin_audit_log(table_name, record_id, action, actor_user_id, old_data, new_data)
  values (tg_table_name, coalesce(v_id,'unknown'), tg_op, auth.uid(), v_old, v_new);

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$function$;

revoke execute on function public.write_admin_audit_log() from public, anon, authenticated;

drop trigger if exists payments_audit_log on public.payments;
create trigger payments_audit_log
after insert or update or delete on public.payments
for each row execute function public.write_admin_audit_log();

drop trigger if exists inscriptions_audit_log on public.inscriptions;
create trigger inscriptions_audit_log
after insert or update or delete on public.inscriptions
for each row execute function public.write_admin_audit_log();

-- Valider une inscription uniquement après confirmation d'au moins 2 000 F
-- explicitement catégorisés comme frais d'inscription.
create or replace function public.assign_candidate_code_on_approval()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_code text;
begin
  if new.status = 'approved' and old.status is distinct from 'approved' then
    if not exists (
      select 1
      from public.payments p
      where p.user_id = new.user_id
        and p.payment_type = 'inscription'
        and p.status = 'confirmed'
      group by p.user_id
      having sum(p.amount) >= 2000
    ) then
      raise exception 'Validation impossible : les frais d''inscription de 2 000 F CFA ne sont pas confirmés.';
    end if;

    update public.profiles
    set candidate_code = coalesce(
      candidate_code,
      'LSP27-' || lpad(nextval('public.lsp27_candidate_number_seq')::text, 4, '0')
    )
    where id = new.user_id
    returning candidate_code into v_code;
  end if;
  return new;
end;
$function$;

revoke execute on function public.assign_candidate_code_on_approval() from public, anon, authenticated;

drop trigger if exists inscriptions_assign_candidate_code on public.inscriptions;
create trigger inscriptions_assign_candidate_code
before update of status on public.inscriptions
for each row execute function public.assign_candidate_code_on_approval();

-- Les cours exigent les deux conditions : inscription approuvée ET
-- au moins 10 000 F CFA de scolarité confirmée.
drop policy if exists courses_read_paid_candidates_or_admin on public.courses;
create policy courses_read_paid_candidates_or_admin
on public.courses for select to authenticated
using (
  (select public.is_admin())
  or (
    is_published
    and exists (
      select 1 from public.inscriptions i
      where i.user_id = (select auth.uid()) and i.status = 'approved'
    )
    and exists (
      select 1 from public.payments p
      where p.user_id = (select auth.uid())
        and p.payment_type = 'tuition'
        and p.status = 'confirmed'
      group by p.user_id
      having sum(p.amount) >= 10000
    )
  )
);

drop policy if exists lessons_read_paid_candidates_or_admin on public.lessons;
create policy lessons_read_paid_candidates_or_admin
on public.lessons for select to authenticated
using (
  (select public.is_admin())
  or (
    exists (
      select 1 from public.courses c
      where c.id = lessons.course_id and c.is_published
    )
    and exists (
      select 1 from public.inscriptions i
      where i.user_id = (select auth.uid()) and i.status = 'approved'
    )
    and exists (
      select 1 from public.payments p
      where p.user_id = (select auth.uid())
        and p.payment_type = 'tuition'
        and p.status = 'confirmed'
      group by p.user_id
      having sum(p.amount) >= 10000
    )
  )
);
