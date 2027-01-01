begin;
create unique index if not exists payments_reference_nonblank_unique
on public.payments(reference)
where reference is not null and btrim(reference)<>'';

create table if not exists public.premium_product_documents (
  service_code text not null check (service_code in ('coffre_fort','guides_premium')),
  document_id uuid not null references public.documents(id) on delete cascade,
  active boolean not null default true,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (service_code,document_id)
);
alter table public.premium_product_documents enable row level security;
revoke all on public.premium_product_documents from public,anon,authenticated;
grant select,insert,update,delete on public.premium_product_documents to service_role;

create table if not exists public.premium_access_payment_links (
  payment_id uuid not null references public.payments(id) on delete restrict,
  user_id uuid not null references public.profiles(id) on delete cascade,
  document_id uuid not null references public.documents(id) on delete cascade,
  service_code text not null check (service_code in ('coffre_fort','guides_premium')),
  granted_by uuid not null references public.profiles(id),
  granted_at timestamptz not null default now(),
  primary key (payment_id,document_id)
);
alter table public.premium_access_payment_links enable row level security;
revoke all on public.premium_access_payment_links from public,anon,authenticated;
grant select,insert,update,delete on public.premium_access_payment_links to service_role;
commit;