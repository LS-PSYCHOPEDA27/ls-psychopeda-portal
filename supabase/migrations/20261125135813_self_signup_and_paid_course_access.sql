
-- 1) Autoriser l'auto-inscription avec un numéro ivoirien valide,
-- sans exiger une prévalidation administrative préalable.
create or replace function public.hook_restrict_candidate_signup(event jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  candidate_phone text;
begin
  candidate_phone := event #>> '{user,phone}';

  if candidate_phone is null or candidate_phone !~ '^\+225[0-9]{10}$' then
    return jsonb_build_object(
      'error', jsonb_build_object(
        'http_code', 403,
        'message', 'Veuillez utiliser un numéro ivoirien au format +225 suivi de 10 chiffres.'
      )
    );
  end if;

  return '{}'::jsonb;
end;
$function$;

revoke execute on function public.hook_restrict_candidate_signup(jsonb) from public, anon, authenticated;
grant execute on function public.hook_restrict_candidate_signup(jsonb) to supabase_auth_admin;

-- 2) Enregistrer explicitement la nature de chaque paiement.
-- Les paiements historiques restent classés "other" jusqu'à vérification administrative.
alter table public.payments
  add column if not exists payment_type text not null default 'other';

alter table public.payments
  drop constraint if exists payments_payment_type_check;

alter table public.payments
  add constraint payments_payment_type_check
  check (payment_type in ('inscription', 'tuition', 'other'));

create index if not exists payments_user_type_status_idx
  on public.payments(user_id, payment_type, status);

-- 3) Enregistrer le téléphone vérifié dans le profil lors de la création Auth.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.profiles(id, email, display_name, phone)
  values(
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    new.phone
  )
  on conflict(id) do update
    set phone = coalesce(excluded.phone, public.profiles.phone),
        email = coalesce(excluded.email, public.profiles.email);
  return new;
end;
$function$;

revoke execute on function public.handle_new_user() from public, anon, authenticated;

-- 4) Cours et leçons : accès candidat après confirmation d'au moins
-- 10 000 F CFA de scolarité (l'inscription de 2 000 F est distincte).
drop policy if exists courses_read_published_admin on public.courses;
create policy courses_read_paid_candidates_or_admin
on public.courses
for select
to authenticated
using (
  (select public.is_admin())
  or (
    is_published
    and exists (
      select 1
      from public.payments p
      where p.user_id = (select auth.uid())
        and p.payment_type = 'tuition'
        and p.status = 'confirmed'
      group by p.user_id
      having sum(p.amount) >= 10000
    )
  )
);

drop policy if exists lessons_read_published_admin on public.lessons;
create policy lessons_read_paid_candidates_or_admin
on public.lessons
for select
to authenticated
using (
  (select public.is_admin())
  or (
    exists (
      select 1
      from public.courses c
      where c.id = lessons.course_id
        and c.is_published
    )
    and exists (
      select 1
      from public.payments p
      where p.user_id = (select auth.uid())
        and p.payment_type = 'tuition'
        and p.status = 'confirmed'
      group by p.user_id
      having sum(p.amount) >= 10000
    )
  )
);
