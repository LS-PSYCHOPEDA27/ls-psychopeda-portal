-- Preserve seven historical dossiers that may legitimately have no linked Auth account.
-- NULL user_id is intentional for legacy records; new candidate flows remain validated by their own RPCs.
begin;
alter table public.inscriptions alter column user_id drop not null;
commit;
