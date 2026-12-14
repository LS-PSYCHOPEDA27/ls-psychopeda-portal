-- Production adaptation of the validated TEST daily-exercise engine.
-- Isolated private quota/submission storage; preserves legacy public.daily_exercise_attempts.
create schema if not exists private;

create table if not exists private.daily_exercise_visitor_quota (
  visitor_key_hash text primary key check (visitor_key_hash ~ '^[0-9a-f]{64}$'),
  attempts_used smallint not null default 0 check (attempts_used between 0 and 2),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists private.daily_exercise_attempt_events (
  request_id uuid primary key,
  visitor_key_hash text not null references private.daily_exercise_visitor_quota(visitor_key_hash) on delete cascade,
  exercise_id text not null check (length(exercise_id) between 1 and 120),
  accepted boolean not null,
  outcome text not null check (outcome in ('accepted','quota_exhausted')),
  created_at timestamptz not null default now()
);
create index if not exists daily_exercise_events_visitor_created_idx
  on private.daily_exercise_attempt_events(visitor_key_hash, created_at desc);
create table if not exists private.daily_exercise_submissions (
  request_id uuid primary key,
  visitor_key_hash text not null check (visitor_key_hash ~ '^[0-9a-f]{64}$'),
  exercise_id text not null check (length(exercise_id) between 1 and 120),
  selected_index smallint not null check (selected_index between 0 and 3),
  answer_index smallint not null check (answer_index between 0 and 3),
  is_correct boolean not null,
  submitted_at timestamptz not null default now(),
  correction_available_at timestamptz not null check (correction_available_at >= submitted_at + interval '3 hours')
);
alter table private.daily_exercise_visitor_quota enable row level security;
alter table private.daily_exercise_attempt_events enable row level security;
alter table private.daily_exercise_submissions enable row level security;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to service_role;
revoke all on private.daily_exercise_visitor_quota from public, anon, authenticated, service_role;
revoke all on private.daily_exercise_attempt_events from public, anon, authenticated, service_role;
revoke all on private.daily_exercise_submissions from public, anon, authenticated, service_role;
grant all on private.daily_exercise_visitor_quota to service_role;
grant all on private.daily_exercise_attempt_events to service_role;
grant all on private.daily_exercise_submissions to service_role;

create or replace function private.consume_daily_exercise_attempt(
  p_visitor_key_hash text, p_exercise_id text, p_request_id uuid
) returns jsonb
language plpgsql security definer set search_path = pg_catalog, private
as $$
declare v_used smallint; v_existing private.daily_exercise_attempt_events%rowtype;
begin
  if p_visitor_key_hash is null or p_visitor_key_hash !~ '^[0-9a-f]{64}$'
     or p_exercise_id is null or length(p_exercise_id) not between 1 and 120
     or p_request_id is null then
    raise exception 'invalid_daily_exercise_attempt' using errcode='22023';
  end if;
  insert into private.daily_exercise_visitor_quota(visitor_key_hash)
  values (p_visitor_key_hash) on conflict (visitor_key_hash) do nothing;
  select attempts_used into v_used from private.daily_exercise_visitor_quota
  where visitor_key_hash=p_visitor_key_hash for update;
  select * into v_existing from private.daily_exercise_attempt_events where request_id=p_request_id;
  if found then
    if v_existing.visitor_key_hash<>p_visitor_key_hash or v_existing.exercise_id<>p_exercise_id then
      raise exception 'idempotency_key_reused' using errcode='22023';
    end if;
    return jsonb_build_object('status','duplicate','accepted',v_existing.accepted,
      'attempts_used',v_used,'attempts_remaining',2-v_used);
  end if;
  if v_used>=2 then
    insert into private.daily_exercise_attempt_events(request_id,visitor_key_hash,exercise_id,accepted,outcome)
    values(p_request_id,p_visitor_key_hash,p_exercise_id,false,'quota_exhausted');
    return jsonb_build_object('status','quota_exhausted','accepted',false,
      'attempts_used',v_used,'attempts_remaining',0);
  end if;
  update private.daily_exercise_visitor_quota
  set attempts_used=attempts_used+1,updated_at=now()
  where visitor_key_hash=p_visitor_key_hash returning attempts_used into v_used;
  insert into private.daily_exercise_attempt_events(request_id,visitor_key_hash,exercise_id,accepted,outcome)
  values(p_request_id,p_visitor_key_hash,p_exercise_id,true,'accepted');
  return jsonb_build_object('status','accepted','accepted',true,
    'attempts_used',v_used,'attempts_remaining',2-v_used);
end;
$$;

create or replace function private.submit_daily_exercise_answer(
  p_visitor_key_hash text,p_exercise_id text,p_request_id uuid,p_selected_index smallint,
  p_answer_index smallint,p_is_correct boolean,p_correction_available_at timestamptz
) returns jsonb language plpgsql security definer set search_path='' as $$
declare v_quota jsonb; v_existing private.daily_exercise_submissions%rowtype;
begin
  if p_selected_index is null or p_selected_index not between 0 and 3
     or p_answer_index is null or p_answer_index not between 0 and 3
     or p_correction_available_at is null or p_correction_available_at<=clock_timestamp() then
    raise exception 'invalid_exercise_submission' using errcode='22023';
  end if;
  v_quota:=private.consume_daily_exercise_attempt(p_visitor_key_hash,p_exercise_id,p_request_id);
  if v_quota->>'status'='accepted' then
    insert into private.daily_exercise_submissions(request_id,visitor_key_hash,exercise_id,
      selected_index,answer_index,is_correct,correction_available_at)
    values(p_request_id,p_visitor_key_hash,p_exercise_id,p_selected_index,p_answer_index,
      p_is_correct,p_correction_available_at);
    return v_quota||jsonb_build_object('correction_available_at',p_correction_available_at);
  end if;
  if v_quota->>'status'='duplicate' then
    select * into v_existing from private.daily_exercise_submissions where request_id=p_request_id;
    if found then return v_quota||jsonb_build_object('correction_available_at',v_existing.correction_available_at); end if;
  end if;
  return v_quota;
end;
$$;

create or replace function private.get_daily_exercise_correction(p_visitor_key_hash text,p_exercise_id text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_submission private.daily_exercise_submissions%rowtype;
begin
  if p_visitor_key_hash is null or p_visitor_key_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'invalid_visitor_key' using errcode='22023';
  end if;
  select * into v_submission from private.daily_exercise_submissions
  where visitor_key_hash=p_visitor_key_hash and exercise_id=p_exercise_id
  order by submitted_at desc limit 1;
  if not found then return jsonb_build_object('status','no_submission'); end if;
  if v_submission.correction_available_at>clock_timestamp() then
    return jsonb_build_object('status','locked','correction_available_at',v_submission.correction_available_at);
  end if;
  return jsonb_build_object('status','available','selected_index',v_submission.selected_index,
    'answer_index',v_submission.answer_index,'is_correct',v_submission.is_correct,
    'submitted_at',v_submission.submitted_at,'correction_available_at',v_submission.correction_available_at);
end;
$$;

create or replace function private.get_daily_exercise_quota(p_visitor_key_hash text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_used smallint;
begin
  if p_visitor_key_hash is null or p_visitor_key_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'invalid_visitor_key' using errcode='22023';
  end if;
  select attempts_used into v_used from private.daily_exercise_visitor_quota
  where visitor_key_hash=p_visitor_key_hash;
  v_used:=coalesce(v_used,0);
  return jsonb_build_object('attempts_used',v_used,'attempts_remaining',greatest(0,2-v_used));
end;
$$;

revoke all on function private.consume_daily_exercise_attempt(text,text,uuid) from public,anon,authenticated;
revoke all on function private.submit_daily_exercise_answer(text,text,uuid,smallint,smallint,boolean,timestamptz) from public,anon,authenticated;
revoke all on function private.get_daily_exercise_correction(text,text) from public,anon,authenticated;
revoke all on function private.get_daily_exercise_quota(text) from public,anon,authenticated;
grant execute on function private.consume_daily_exercise_attempt(text,text,uuid) to service_role;
grant execute on function private.submit_daily_exercise_answer(text,text,uuid,smallint,smallint,boolean,timestamptz) to service_role;
grant execute on function private.get_daily_exercise_correction(text,text) to service_role;
grant execute on function private.get_daily_exercise_quota(text) to service_role;

create or replace function public.submit_daily_exercise_answer(
  p_visitor_key_hash text,p_exercise_id text,p_request_id uuid,p_selected_index smallint,
  p_answer_index smallint,p_is_correct boolean,p_correction_available_at timestamptz
) returns jsonb language sql security definer set search_path='' as $$
  select private.submit_daily_exercise_answer(p_visitor_key_hash,p_exercise_id,p_request_id,
    p_selected_index,p_answer_index,p_is_correct,p_correction_available_at)
$$;
create or replace function public.get_daily_exercise_correction(p_visitor_key_hash text,p_exercise_id text)
returns jsonb language sql security definer set search_path='' as $$
  select private.get_daily_exercise_correction(p_visitor_key_hash,p_exercise_id)
$$;
create or replace function public.get_daily_exercise_quota(p_visitor_key_hash text)
returns jsonb language sql security definer set search_path='' as $$
  select private.get_daily_exercise_quota(p_visitor_key_hash)
$$;
revoke all on function public.submit_daily_exercise_answer(text,text,uuid,smallint,smallint,boolean,timestamptz) from public,anon,authenticated;
revoke all on function public.get_daily_exercise_correction(text,text) from public,anon,authenticated;
revoke all on function public.get_daily_exercise_quota(text) from public,anon,authenticated;
grant execute on function public.submit_daily_exercise_answer(text,text,uuid,smallint,smallint,boolean,timestamptz) to service_role;
grant execute on function public.get_daily_exercise_correction(text,text) to service_role;
grant execute on function public.get_daily_exercise_quota(text) to service_role;

comment on schema private is 'Internal LS-PSYCHOPEDA application schema; not exposed through Supabase Data API.';
comment on table private.daily_exercise_visitor_quota is 'Two-attempt daily exercise quota keyed by HMAC of verified candidate email.';
comment on table private.daily_exercise_attempt_events is 'Idempotent audit events for daily exercise attempt consumption.';
comment on table private.daily_exercise_submissions is 'Private candidate answer submissions; never exposed directly to browser roles.';
