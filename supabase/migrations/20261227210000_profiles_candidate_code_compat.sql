-- Keep TEST profiles schema compatible with the official candidate list API.
alter table public.profiles add column if not exists candidate_code text;
