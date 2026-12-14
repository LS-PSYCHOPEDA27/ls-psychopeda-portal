
create table if not exists public.candidate_pre_registrations (
  id uuid primary key default gen_random_uuid(),
  full_name text not null check (char_length(btrim(full_name)) between 2 and 160),
  registration_paid_at date not null,
  registration_amount integer not null default 2000 check (registration_amount = 2000),
  registration_validation_status text not null default 'prevalidated'
    check (registration_validation_status in ('prevalidated','claimed','cancelled')),
  validation_basis text not null default 'manual_review_by_platform_director',
  validated_by uuid not null references auth.users(id),
  validated_at timestamptz not null default now(),
  phone text,
  auth_user_id uuid unique references auth.users(id) on delete set null,
  account_claimed_at timestamptz,
  tuition_advance_amount integer not null default 0 check (tuition_advance_amount >= 0),
  tuition_advance_paid_at date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint candidate_pre_registrations_phone_unique unique (phone),
  constraint tuition_advance_pair_check check (
    (tuition_advance_amount = 0 and tuition_advance_paid_at is null)
    or (tuition_advance_amount > 0 and tuition_advance_paid_at is not null)
  )
);

alter table public.candidate_pre_registrations enable row level security;

revoke all on table public.candidate_pre_registrations from anon, public;
grant select, insert, update on table public.candidate_pre_registrations to authenticated;

drop policy if exists candidate_pre_registrations_admin_only on public.candidate_pre_registrations;
create policy candidate_pre_registrations_admin_only
on public.candidate_pre_registrations
for all
to authenticated
using (public.is_admin())
with check (public.is_admin());

insert into public.candidate_pre_registrations
  (full_name, registration_paid_at, registration_amount, validation_basis, validated_by)
select v.full_name, v.paid_at::date, 2000, 'manual_review_by_platform_director_from_submitted_screenshot', 'cea8b376-8c7a-4f8e-bc1f-1d0a99225631'::uuid
from (values
  ('KOUADIO KOUAKOU VALERY PARFAIT', '2026-10-29'),
  ('EDI MANI HOLDRIGUE', '2026-10-30'),
  ('KOUADIO KOUADIO JEAN DELMAS', '2026-11-04'),
  ('AIMÉE SYLVIA ÉPOUSE BEUGRÉ', '2026-11-04'),
  ('GOA NÉE KONÉ TCHÉKIBÉ KEIWOUO', '2026-11-10'),
  ('KOUADIO N''DRI CATHERINE', '2026-11-17'),
  ('KOUADIO JOSELYNE', '2026-11-21')
) as v(full_name, paid_at)
where not exists (
  select 1 from public.candidate_pre_registrations c
  where lower(c.full_name) = lower(v.full_name)
    and c.registration_paid_at = v.paid_at::date
);

update public.candidate_pre_registrations
set tuition_advance_amount = 10000,
    tuition_advance_paid_at = date '2026-11-17',
    updated_at = now()
where lower(full_name) = lower('EDI MANI HOLDRIGUE')
  and registration_paid_at = date '2026-10-30';
