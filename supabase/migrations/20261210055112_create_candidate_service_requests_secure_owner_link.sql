
create table if not exists public.candidate_service_requests (
  id uuid primary key default gen_random_uuid(),
  reference text not null unique,
  service_type text not null check (service_type in ('registration','diagnostic','plan_cadenas','premium_guide','moteur_urgence','coffre_fort')),
  full_name text not null check (char_length(btrim(full_name)) between 2 and 160),
  phone text not null check (char_length(phone) between 8 and 30),
  email text,
  pathway text,
  target_exam text,
  expected_amount integer not null check (expected_amount in (1000,2000,5000)),
  details jsonb not null default '{}'::jsonb,
  request_status text not null default 'received' check (request_status in ('received','in_review','completed','cancelled')),
  payment_status text not null default 'pending' check (payment_status in ('pending','confirmed','rejected')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  lead_source_first text,
  lead_source_last text,
  utm_source text,
  utm_medium text,
  utm_campaign text,
  campaign_code text,
  deliverable_status text not null default 'not_started' check (deliverable_status in ('not_started','in_preparation','ready','delivered')),
  deliverable_note text,
  deliverable_document_id uuid references public.documents(id) on delete set null,
  delivered_at timestamptz,
  delivered_by uuid references auth.users(id) on delete set null,
  lead_source_detail text,
  user_id uuid references auth.users(id) on delete set null
);

create index if not exists candidate_service_requests_created_at_idx
  on public.candidate_service_requests (created_at desc);
create index if not exists candidate_service_requests_service_status_idx
  on public.candidate_service_requests (service_type, request_status, payment_status);
create index if not exists candidate_service_requests_user_id_idx
  on public.candidate_service_requests (user_id) where user_id is not null;

alter table public.candidate_service_requests enable row level security;

drop policy if exists candidate_service_requests_admin_read on public.candidate_service_requests;
create policy candidate_service_requests_admin_read
  on public.candidate_service_requests for select to authenticated
  using ((select private.is_admin()));

drop policy if exists candidate_service_requests_owner_read on public.candidate_service_requests;
create policy candidate_service_requests_owner_read
  on public.candidate_service_requests for select to authenticated
  using ((select auth.uid()) = user_id);

revoke all on public.candidate_service_requests from anon;
revoke all on public.candidate_service_requests from authenticated;
grant select on public.candidate_service_requests to authenticated;
