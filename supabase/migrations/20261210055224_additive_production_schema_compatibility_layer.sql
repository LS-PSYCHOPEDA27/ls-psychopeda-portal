
-- Additive compatibility layer: preserve existing production columns and records.
alter table public.courses
  add column if not exists access_level text not null default 'full',
  add column if not exists subject text not null default 'logique',
  add column if not exists formation text,
  add column if not exists sort_order integer not null default 0;
alter table public.documents
  add column if not exists access_level text not null default 'full',
  add column if not exists course_id uuid;
alter table public.lessons
  add column if not exists body_md text,
  add column if not exists access_level text not null default 'full',
  add column if not exists is_published boolean not null default false,
  add column if not exists updated_at timestamptz not null default now();
alter table public.inscriptions
  add column if not exists approved_by uuid,
  add column if not exists approved_at timestamptz,
  add column if not exists admin_note text,
  add column if not exists updated_at timestamptz not null default now(),
  add column if not exists tuition_due integer,
  add column if not exists registration_fee integer;
alter table public.payments
  add column if not exists service_code text,
  add column if not exists service_label text,
  add column if not exists candidate_name text,
  add column if not exists candidate_phone text,
  add column if not exists currency text not null default 'XOF',
  add column if not exists provider_reference text,
  add column if not exists provider_status text,
  add column if not exists provider_payload jsonb not null default '{}'::jsonb,
  add column if not exists checkout_url text,
  add column if not exists confirmed_at timestamptz,
  add column if not exists diagnostic_request_id uuid,
  add column if not exists access_token_hash text,
  add column if not exists service_request_id uuid,
  add column if not exists inscription_id uuid;
alter table public.announcements
  add column if not exists body text,
  add column if not exists audience text not null default 'all',
  add column if not exists is_published boolean not null default false,
  add column if not exists publish_at timestamptz not null default now(),
  add column if not exists expires_at timestamptz,
  add column if not exists created_by uuid,
  add column if not exists updated_at timestamptz not null default now();
alter table public.diagnostic_requests
  add column if not exists admin_note text,
  add column if not exists lead_source_first text,
  add column if not exists lead_source_last text,
  add column if not exists lead_source_detail text,
  add column if not exists utm_source text,
  add column if not exists utm_medium text,
  add column if not exists utm_campaign text,
  add column if not exists campaign_code text,
  add column if not exists deliverable_status text not null default 'not_started',
  add column if not exists deliverable_note text,
  add column if not exists delivered_at timestamptz,
  add column if not exists delivered_by uuid;
alter table public.profiles
  add column if not exists tuition_threshold_reached_at timestamptz;
alter table public.admin_audit_log
  add column if not exists created_at timestamptz not null default now();

do $$
begin
  if not exists (select 1 from pg_constraint where conname='documents_course_id_fkey' and conrelid='public.documents'::regclass) then
    alter table public.documents add constraint documents_course_id_fkey foreign key(course_id) references public.courses(id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conname='payments_diagnostic_request_id_fkey' and conrelid='public.payments'::regclass) then
    alter table public.payments add constraint payments_diagnostic_request_id_fkey foreign key(diagnostic_request_id) references public.diagnostic_requests(id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conname='payments_service_request_id_fkey' and conrelid='public.payments'::regclass) then
    alter table public.payments add constraint payments_service_request_id_fkey foreign key(service_request_id) references public.candidate_service_requests(id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conname='payments_inscription_id_fkey' and conrelid='public.payments'::regclass) then
    alter table public.payments add constraint payments_inscription_id_fkey foreign key(inscription_id) references public.inscriptions(id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conname='inscriptions_approved_by_fkey' and conrelid='public.inscriptions'::regclass) then
    alter table public.inscriptions add constraint inscriptions_approved_by_fkey foreign key(approved_by) references auth.users(id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conname='diagnostic_requests_delivered_by_fkey' and conrelid='public.diagnostic_requests'::regclass) then
    alter table public.diagnostic_requests add constraint diagnostic_requests_delivered_by_fkey foreign key(delivered_by) references auth.users(id) on delete set null;
  end if;
end $$;

create index if not exists payments_service_request_id_idx on public.payments(service_request_id);
create index if not exists payments_inscription_id_idx on public.payments(inscription_id);
create index if not exists inscriptions_user_id_idx on public.inscriptions(user_id);
