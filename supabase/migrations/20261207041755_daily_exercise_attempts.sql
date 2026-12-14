create table if not exists public.daily_exercise_attempts (
  session_hash text not null,
  question_id text not null,
  attempts integer not null default 0 check (attempts between 0 and 2),
  updated_at timestamptz not null default now(),
  primary key (session_hash, question_id),
  check (session_hash ~ '^[a-f0-9]{64}$')
);
alter table public.daily_exercise_attempts enable row level security;
revoke all on public.daily_exercise_attempts from anon, authenticated;
grant select, insert, update, delete on public.daily_exercise_attempts to service_role;

create or replace function public.consume_daily_exercise_attempt(p_session_hash text, p_question_id text)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare current_count integer;
begin
  if p_session_hash !~ '^[a-f0-9]{64}$' or p_question_id !~ '^[a-z0-9-]{1,80}$' then
    raise exception 'Paramètres invalides';
  end if;
  insert into public.daily_exercise_attempts(session_hash, question_id, attempts)
  values (p_session_hash, p_question_id, 0)
  on conflict (session_hash, question_id) do nothing;
  update public.daily_exercise_attempts
     set attempts = attempts + 1, updated_at = now()
   where session_hash = p_session_hash and question_id = p_question_id and attempts < 2
   returning attempts into current_count;
  if current_count is null then
    return jsonb_build_object('accepted', false, 'attempts_used', 2);
  end if;
  return jsonb_build_object('accepted', true, 'attempts_used', current_count);
end;
$$;
revoke all on function public.consume_daily_exercise_attempt(text, text) from public, anon, authenticated;
grant execute on function public.consume_daily_exercise_attempt(text, text) to service_role;