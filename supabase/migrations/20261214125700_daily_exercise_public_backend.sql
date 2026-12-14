-- Additive production implementation for the daily exercise quota and delayed correction flow.
-- The legacy public.daily_exercise_attempts table is intentionally left untouched.
-- Browser roles cannot read/write the private quota/submission tables or execute these RPCs.

do $$
begin
  if to_regclass('public.daily_exercises') is null then
    raise exception 'public.daily_exercises must exist before installing the daily exercise backend';
  end if;
end;
$$;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to service_role;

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
  outcome text not null check (outcome in ('accepted', 'quota_exhausted')),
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
  correction_available_at timestamptz not null,
  constraint daily_exercise_submissions_delay
    check (correction_available_at >= submitted_at + interval '3 hours')
);

create index if not exists daily_exercise_submissions_visitor_exercise_idx
  on private.daily_exercise_submissions(visitor_key_hash, exercise_id, submitted_at desc);

alter table private.daily_exercise_visitor_quota enable row level security;
alter table private.daily_exercise_attempt_events enable row level security;
alter table private.daily_exercise_submissions enable row level security;

revoke all on private.daily_exercise_visitor_quota from public, anon, authenticated;
revoke all on private.daily_exercise_attempt_events from public, anon, authenticated;
revoke all on private.daily_exercise_submissions from public, anon, authenticated;

create or replace function private.consume_daily_exercise_attempt(
  p_visitor_key_hash text, p_exercise_id text, p_request_id uuid
)
returns jsonb language plpgsql security definer set search_path = ''
as $function$
declare
  v_used smallint;
  v_existing private.daily_exercise_attempt_events%rowtype;
begin
  if p_visitor_key_hash is null or p_visitor_key_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'invalid_visitor_key' using errcode = '22023';
  end if;
  if p_exercise_id is null or length(p_exercise_id) not between 1 and 120 then
    raise exception 'invalid_exercise_id' using errcode = '22023';
  end if;
  if p_request_id is null then
    raise exception 'invalid_request_id' using errcode = '22023';
  end if;

  insert into private.daily_exercise_visitor_quota(visitor_key_hash)
  values (p_visitor_key_hash) on conflict (visitor_key_hash) do nothing;

  select q.attempts_used into v_used
  from private.daily_exercise_visitor_quota q
  where q.visitor_key_hash = p_visitor_key_hash
  for update;

  select * into v_existing
  from private.daily_exercise_attempt_events e
  where e.request_id = p_request_id;

  if found then
    if v_existing.visitor_key_hash <> p_visitor_key_hash
       or v_existing.exercise_id <> p_exercise_id then
      raise exception 'idempotency_key_reused' using errcode = '22023';
    end if;
    return jsonb_build_object('status','duplicate','accepted',v_existing.accepted,
      'attempts_used',v_used,'attempts_remaining',2-v_used);
  end if;

  if v_used >= 2 then
    insert into private.daily_exercise_attempt_events(
      request_id,visitor_key_hash,exercise_id,accepted,outcome
    ) values (p_request_id,p_visitor_key_hash,p_exercise_id,false,'quota_exhausted');
    return jsonb_build_object('status','quota_exhausted','accepted',false,
      'attempts_used',v_used,'attempts_remaining',0);
  end if;

  update private.daily_exercise_visitor_quota
  set attempts_used=attempts_used+1,updated_at=clock_timestamp()
  where visitor_key_hash=p_visitor_key_hash
  returning attempts_used into v_used;

  insert into private.daily_exercise_attempt_events(
    request_id,visitor_key_hash,exercise_id,accepted,outcome
  ) values (p_request_id,p_visitor_key_hash,p_exercise_id,true,'accepted');

  return jsonb_build_object('status','accepted','accepted',true,
    'attempts_used',v_used,'attempts_remaining',2-v_used);
end;
$function$;

create or replace function private.get_daily_exercise_quota(p_visitor_key_hash text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $function$
declare v_used smallint;
begin
  if p_visitor_key_hash is null or p_visitor_key_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'invalid_visitor_key' using errcode = '22023';
  end if;
  select q.attempts_used into v_used
  from private.daily_exercise_visitor_quota q
  where q.visitor_key_hash=p_visitor_key_hash;
  v_used:=coalesce(v_used,0);
  return jsonb_build_object('attempts_used',v_used,'attempts_remaining',greatest(0,2-v_used));
end;
$function$;

create or replace function private.submit_daily_exercise_answer(
  p_visitor_key_hash text,p_exercise_id text,p_request_id uuid,
  p_selected_index smallint,p_answer_index smallint,p_is_correct boolean,
  p_correction_available_at timestamptz
)
returns jsonb language plpgsql security definer set search_path = ''
as $function$
declare
  v_quota jsonb;
  v_existing private.daily_exercise_submissions%rowtype;
  v_now timestamptz := clock_timestamp();
  v_available timestamptz;
begin
  if p_selected_index is null or p_selected_index not between 0 and 3
     or p_answer_index is null or p_answer_index not between 0 and 3
     or p_request_id is null
     or p_correction_available_at is null then
    raise exception 'invalid_exercise_submission' using errcode = '22023';
  end if;
  if p_visitor_key_hash is null or p_visitor_key_hash !~ '^[0-9a-f]{64}$'
     or p_exercise_id is null or length(p_exercise_id) not between 1 and 120 then
    raise exception 'invalid_exercise_identity' using errcode = '22023';
  end if;

  select * into v_existing from private.daily_exercise_submissions s
  where s.request_id=p_request_id;
  if found then
    if v_existing.visitor_key_hash<>p_visitor_key_hash
       or v_existing.exercise_id<>p_exercise_id
       or v_existing.selected_index<>p_selected_index then
      raise exception 'idempotency_key_reused' using errcode = '22023';
    end if;
    return jsonb_build_object('status','duplicate','attempts_used',null,
      'attempts_remaining',null,'correction_available_at',v_existing.correction_available_at);
  end if;

  v_quota:=private.consume_daily_exercise_attempt(p_visitor_key_hash,p_exercise_id,p_request_id);
  if v_quota->>'status'='accepted' then
    -- Compute the minimum three-hour delay on the database clock to avoid
    -- millisecond timing failures between the Edge Function and PostgreSQL.
    v_available:=greatest(p_correction_available_at,v_now+interval '3 hours');
    insert into private.daily_exercise_submissions(
      request_id,visitor_key_hash,exercise_id,selected_index,answer_index,
      is_correct,submitted_at,correction_available_at
    ) values (
      p_request_id,p_visitor_key_hash,p_exercise_id,p_selected_index,p_answer_index,
      p_is_correct,v_now,v_available
    );
    return v_quota||jsonb_build_object('correction_available_at',v_available);
  end if;

  if v_quota->>'status'='duplicate' then
    select * into v_existing from private.daily_exercise_submissions s
    where s.request_id=p_request_id;
    if found then
      return v_quota||jsonb_build_object('correction_available_at',v_existing.correction_available_at);
    end if;
  end if;
  return v_quota;
end;
$function$;

create or replace function private.get_daily_exercise_correction(
  p_visitor_key_hash text,p_exercise_id text
)
returns jsonb language plpgsql security definer set search_path = ''
as $function$
declare v_submission private.daily_exercise_submissions%rowtype;
begin
  if p_visitor_key_hash is null or p_visitor_key_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'invalid_visitor_key' using errcode = '22023';
  end if;
  select * into v_submission from private.daily_exercise_submissions s
  where s.visitor_key_hash=p_visitor_key_hash and s.exercise_id=p_exercise_id
  order by s.submitted_at desc limit 1;
  if not found then return jsonb_build_object('status','no_submission'); end if;
  if v_submission.correction_available_at>clock_timestamp() then
    return jsonb_build_object('status','locked','correction_available_at',v_submission.correction_available_at);
  end if;
  return jsonb_build_object('status','available','selected_index',v_submission.selected_index,
    'answer_index',v_submission.answer_index,'is_correct',v_submission.is_correct,
    'submitted_at',v_submission.submitted_at,'correction_available_at',v_submission.correction_available_at);
end;
$function$;

create or replace function public.get_daily_exercise_quota(p_visitor_key_hash text)
returns jsonb language sql security definer set search_path = ''
as $function$ select private.get_daily_exercise_quota(p_visitor_key_hash); $function$;

create or replace function public.submit_daily_exercise_answer(
  p_visitor_key_hash text,p_exercise_id text,p_request_id uuid,
  p_selected_index smallint,p_answer_index smallint,p_is_correct boolean,
  p_correction_available_at timestamptz
)
returns jsonb language sql security definer set search_path = ''
as $function$
  select private.submit_daily_exercise_answer(p_visitor_key_hash,p_exercise_id,p_request_id,
    p_selected_index,p_answer_index,p_is_correct,p_correction_available_at);
$function$;

create or replace function public.get_daily_exercise_correction(p_visitor_key_hash text,p_exercise_id text)
returns jsonb language sql security definer set search_path = ''
as $function$ select private.get_daily_exercise_correction(p_visitor_key_hash,p_exercise_id); $function$;

create or replace function public.admin_upsert_daily_exercise(
  p_exercise_id text,p_exercise_date date,p_subject text,p_title text,p_question text,
  p_options jsonb,p_answer_index smallint,p_explanation text,p_position integer,
  p_is_published boolean,p_admin_id uuid
)
returns text language plpgsql security definer set search_path = ''
as $function$
declare v_old jsonb;
begin
  if p_admin_id is null or not exists (
    select 1 from public.profiles p where p.id=p_admin_id and p.role='admin'
  ) then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_subject is null or p_subject not in ('logique','sgfp','psychopedagogie')
     or p_exercise_id is null or length(p_exercise_id) not between 1 and 120
     or char_length(btrim(coalesce(p_title,''))) not between 3 and 180
     or char_length(btrim(coalesce(p_question,''))) not between 5 and 4000
     or coalesce(jsonb_typeof(p_options),'') <> 'array'
     or p_answer_index is null or p_answer_index not between 0 and 3
     or char_length(btrim(coalesce(p_explanation,''))) not between 3 and 5000 then
    raise exception 'invalid_daily_exercise' using errcode='22023';
  end if;
  if jsonb_array_length(p_options) <> 4 then
    raise exception 'invalid_daily_exercise_options' using errcode='22023';
  end if;

  select to_jsonb(e) into v_old from public.daily_exercises e
  where e.id=p_exercise_id for update;

  insert into public.daily_exercises(
    id,exercise_date,subject,title,question,options,answer_index,explanation,
    position,is_published,created_by
  ) values (
    p_exercise_id,coalesce(p_exercise_date,current_date),p_subject,left(btrim(p_title),180),
    btrim(p_question),p_options,p_answer_index,btrim(p_explanation),
    greatest(0,coalesce(p_position,0)),coalesce(p_is_published,false),p_admin_id
  )
  on conflict(id) do update set
    exercise_date=excluded.exercise_date,subject=excluded.subject,title=excluded.title,
    question=excluded.question,options=excluded.options,answer_index=excluded.answer_index,
    explanation=excluded.explanation,position=excluded.position,
    is_published=excluded.is_published,updated_at=clock_timestamp();

  insert into public.admin_audit_log(
    table_name,record_id,action,actor_user_id,old_data,new_data
  ) values (
    'daily_exercises',p_exercise_id,case when v_old is null then 'created' else 'updated' end,
    p_admin_id,v_old,(select to_jsonb(e) from public.daily_exercises e where e.id=p_exercise_id)
  );
  return p_exercise_id;
end;
$function$;

revoke all on function private.consume_daily_exercise_attempt(text,text,uuid) from public,anon,authenticated;
revoke all on function private.get_daily_exercise_quota(text) from public,anon,authenticated;
revoke all on function private.submit_daily_exercise_answer(text,text,uuid,smallint,smallint,boolean,timestamptz) from public,anon,authenticated;
revoke all on function private.get_daily_exercise_correction(text,text) from public,anon,authenticated;
revoke all on function public.get_daily_exercise_quota(text) from public,anon,authenticated;
revoke all on function public.submit_daily_exercise_answer(text,text,uuid,smallint,smallint,boolean,timestamptz) from public,anon,authenticated;
revoke all on function public.get_daily_exercise_correction(text,text) from public,anon,authenticated;
revoke all on function public.admin_upsert_daily_exercise(text,date,text,text,text,jsonb,smallint,text,integer,boolean,uuid) from public,anon,authenticated;

grant execute on function public.get_daily_exercise_quota(text) to service_role;
grant execute on function public.submit_daily_exercise_answer(text,text,uuid,smallint,smallint,boolean,timestamptz) to service_role;
grant execute on function public.get_daily_exercise_correction(text,text) to service_role;
grant execute on function public.admin_upsert_daily_exercise(text,date,text,text,text,jsonb,smallint,text,integer,boolean,uuid) to service_role;

comment on table private.daily_exercise_visitor_quota is 'Private two-attempt quota keyed by an HMAC of a verified candidate email.';
comment on table private.daily_exercise_attempt_events is 'Private idempotency and audit events for daily exercise attempts.';
comment on table private.daily_exercise_submissions is 'Private answer submissions; corrections remain unavailable for at least three hours.';
