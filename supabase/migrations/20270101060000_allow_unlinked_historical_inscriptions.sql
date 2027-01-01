-- Preserve historical dossiers without an Auth account; new self-service registrations remain validated by the portal RPCs.
begin;
alter table public.inscriptions alter column user_id drop not null;
commit;
