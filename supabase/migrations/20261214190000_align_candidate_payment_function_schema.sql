-- Align production payment and diagnostic columns with the candidate portal contract.
-- Safe to apply on TEST first; preserves existing rows and does not confirm any payment.

alter table public.diagnostic_requests
  add column if not exists email text;

alter table public.diagnostic_requests
  alter column phone drop not null;

alter table public.payments
  drop constraint if exists payments_method_check;

alter table public.payments
  add constraint payments_method_check
  check (method = any (array['manual','wave','orange_money','mtn_momo','other']::text[]));

alter table public.payments
  drop constraint if exists payments_payment_type_check;

alter table public.payments
  add constraint payments_payment_type_check
  check (payment_type = any (array['inscription','tuition','scolarite','auscultation','coffre_fort','guides_premium','other']::text[]));
