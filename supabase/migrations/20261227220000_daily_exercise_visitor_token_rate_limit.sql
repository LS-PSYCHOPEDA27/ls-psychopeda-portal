create schema if not exists private;
create table if not exists private.daily_exercise_visitor_token_rate_limits (
  scope text not null check (scope in ('ip_hour','ip_day','device_hour','device_day')),
  key_hash text not null check (key_hash ~ '^[0-9a-f]{64}$'),
  window_started_at timestamptz not null,
  hit_count integer not null check (hit_count>=1),
  updated_at timestamptz not null default now(),
  primary key(scope,key_hash)
);
alter table private.daily_exercise_visitor_token_rate_limits enable row level security;
revoke all on table private.daily_exercise_visitor_token_rate_limits from public,anon,authenticated,service_role;
create index if not exists daily_exercise_visitor_token_rate_limits_updated_at_idx
  on private.daily_exercise_visitor_token_rate_limits(updated_at);

create or replace function public.consume_daily_exercise_visitor_token_rate_limit(
  p_ip_hash text,p_device_hash text
)
returns table(
  allowed boolean,hits_ip_hour integer,hits_ip_day integer,
  hits_device_hour integer,hits_device_day integer,retry_after_seconds integer
)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_now timestamptz:=clock_timestamp();
  v_scope text; v_key text; v_window integer; v_limit integer;
  v_start timestamptz; v_hits integer;
  v_allowed boolean:=true; v_retry integer:=0;
  v_ip_hour integer:=0; v_ip_day integer:=0;
  v_device_hour integer:=0; v_device_day integer:=0;
begin
  if p_ip_hash is null or p_ip_hash !~ '^[0-9a-f]{64}$'
     or p_device_hash is null or p_device_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'invalid_visitor_rate_limit_key' using errcode='22023';
  end if;

  delete from private.daily_exercise_visitor_token_rate_limits
  where updated_at < v_now - interval '7 days';

  for v_scope,v_key,v_window,v_limit in
    select * from (values
      ('ip_hour',p_ip_hash,3600,100),
      ('ip_day',p_ip_hash,86400,500),
      ('device_hour',p_device_hash,3600,10),
      ('device_day',p_device_hash,86400,30)
    ) as limits(scope,key_hash,window_seconds,limit_count)
  loop
    v_start:=to_timestamp(floor(extract(epoch from v_now)/v_window)*v_window);
    insert into private.daily_exercise_visitor_token_rate_limits
      (scope,key_hash,window_started_at,hit_count,updated_at)
    values(v_scope,v_key,v_start,1,v_now)
    on conflict(scope,key_hash) do update
      set window_started_at=case
            when private.daily_exercise_visitor_token_rate_limits.window_started_at
                 + make_interval(secs=>v_window)<=v_now
            then excluded.window_started_at
            else private.daily_exercise_visitor_token_rate_limits.window_started_at end,
          hit_count=case
            when private.daily_exercise_visitor_token_rate_limits.window_started_at
                 + make_interval(secs=>v_window)<=v_now
            then 1
            else private.daily_exercise_visitor_token_rate_limits.hit_count+1 end,
          updated_at=v_now
    returning window_started_at,hit_count into v_start,v_hits;

    if v_scope='ip_hour' then v_ip_hour:=v_hits; end if;
    if v_scope='ip_day' then v_ip_day:=v_hits; end if;
    if v_scope='device_hour' then v_device_hour:=v_hits; end if;
    if v_scope='device_day' then v_device_day:=v_hits; end if;

    if v_hits>v_limit then
      v_allowed:=false;
      v_retry:=greatest(v_retry,ceil(extract(epoch from
        (v_start+make_interval(secs=>v_window)-v_now)))::integer);
    end if;
  end loop;

  return query select v_allowed,v_ip_hour,v_ip_day,v_device_hour,v_device_day,v_retry;
end;
$function$;
revoke all on function public.consume_daily_exercise_visitor_token_rate_limit(text,text)
  from public,anon,authenticated;
grant execute on function public.consume_daily_exercise_visitor_token_rate_limit(text,text)
  to service_role;
