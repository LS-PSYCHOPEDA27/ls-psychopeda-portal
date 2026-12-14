alter table public.email_notification_outbox
  add column if not exists locked_at timestamptz;

create or replace function public.claim_email_notification_batch(p_limit integer default 20)
returns setof public.email_notification_outbox
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise insufficient_privilege using message = 'service_role required';
  end if;

  return query
  with candidates as (
    select id
    from public.email_notification_outbox
    where (
      (status in ('pending','failed') and attempt_count < 5)
      or (status = 'processing' and locked_at < now() - interval '10 minutes' and attempt_count < 5)
    )
    order by created_at
    for update skip locked
    limit greatest(1, least(coalesce(p_limit, 20), 50))
  )
  update public.email_notification_outbox as outbox
     set status = 'processing', locked_at = now()
    from candidates
   where outbox.id = candidates.id
  returning outbox.*;
end;
$$;

revoke all on function public.claim_email_notification_batch(integer) from public, anon, authenticated;
grant execute on function public.claim_email_notification_batch(integer) to service_role;