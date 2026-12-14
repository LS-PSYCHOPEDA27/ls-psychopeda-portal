create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to service_role;

create table if not exists private.platform_identity_registry (
  email text primary key,
  identity_kind text not null check (identity_kind in ('institutional_site_account','owner_admin_candidate')),
  is_site_owner boolean not null default false,
  is_admin boolean not null default false,
  is_candidate boolean not null default false,
  auth_user_present_at_2026_12_13 boolean not null,
  operational_note text not null,
  updated_at timestamptz not null default now(),
  constraint platform_identity_registry_email_lower check (email = lower(btrim(email)))
);

alter table private.platform_identity_registry enable row level security;
revoke all on private.platform_identity_registry from public, anon, authenticated;
grant all on private.platform_identity_registry to service_role;

-- REDACTION DE CONFIDENTIALITE :
-- Les adresses de comptes et les notes individuelles sont conservees dans
-- la base PRODUCTION et ne sont pas reproduites dans ce depot public.
-- Ce fichier est une archive et ne doit pas etre rejoue.
