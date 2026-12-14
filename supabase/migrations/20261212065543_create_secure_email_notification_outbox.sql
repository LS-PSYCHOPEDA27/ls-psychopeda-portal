create table if not exists public.email_notification_outbox (
  id uuid primary key default gen_random_uuid(),
  event_type text not null,
  source_table text not null,
  source_id uuid,
  recipient_emails text[] not null default array['lspsychopeda.contact@gmail.com','agnimeladouaikpajb8@gmail.com']::text[],
  subject text not null,
  body_text text not null,
  status text not null default 'pending' check (status in ('pending','processing','sent','failed')),
  attempt_count integer not null default 0 check (attempt_count >= 0 and attempt_count <= 5),
  last_error text,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);
create index if not exists email_notification_outbox_pending_idx
  on public.email_notification_outbox (created_at)
  where status in ('pending','failed');
alter table public.email_notification_outbox enable row level security;
revoke all on public.email_notification_outbox from anon, authenticated;
grant select, insert, update, delete on public.email_notification_outbox to service_role;