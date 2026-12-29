create table if not exists private.user_role_grants (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role = 'finance_agent'),
  granted_by uuid not null references auth.users(id),
  granted_at timestamptz not null default now(),
  revoked_at timestamptz,
  reason text,
  constraint user_role_grants_user_role_unique unique (user_id, role)
);
alter table private.user_role_grants enable row level security;
revoke all on table private.user_role_grants from anon, authenticated;
grant all on table private.user_role_grants to service_role;

create or replace function private.is_finance_agent()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'finance_agent')
  or exists (select 1 from private.user_role_grants g where g.user_id = (select auth.uid()) and g.role = 'finance_agent' and g.revoked_at is null);
$$;
revoke all on function private.is_finance_agent() from public, anon;
grant execute on function private.is_finance_agent() to authenticated, service_role;

create or replace function public.admin_verify_payment(p_payment_id uuid,p_decision text,p_reason text,p_admin_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_allowed boolean;
begin
  if p_admin_id is null then raise exception 'admin_role_required' using errcode='42501'; end if;
  select (pr.role in ('admin','finance_agent') or exists (
    select 1 from private.user_role_grants g where g.user_id=p_admin_id and g.role='finance_agent' and g.revoked_at is null
  )) into v_allowed from public.profiles pr where pr.id=p_admin_id;
  if coalesce(v_allowed,false) is not true then raise exception 'admin_role_required' using errcode='42501'; end if;
  perform set_config('request.jwt.claim.sub',p_admin_id::text,true);
  return private.admin_verify_payment_internal(p_payment_id,p_decision,p_reason,p_admin_id);
end;
$$;
revoke all on function public.admin_verify_payment(uuid,text,text,uuid) from public,anon,authenticated;
grant execute on function public.admin_verify_payment(uuid,text,text,uuid) to service_role;

create or replace function public.has_finance_agent_access(p_user_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.profiles p where p.id=p_user_id and p.role in ('admin','finance_agent'))
  or exists (select 1 from private.user_role_grants g where g.user_id=p_user_id and g.role='finance_agent' and g.revoked_at is null);
$$;
revoke all on function public.has_finance_agent_access(uuid) from public,anon,authenticated;
grant execute on function public.has_finance_agent_access(uuid) to service_role;

insert into private.user_role_grants(user_id,role,granted_by,reason)
values ('cea8b376-8c7a-4f8e-bc1f-1d0a99225631','finance_agent','cea8b376-8c7a-4f8e-bc1f-1d0a99225631','Habilitation financière secondaire autorisée; rôle admin conservé.')
on conflict(user_id,role) do update set revoked_at=null,granted_by=excluded.granted_by,granted_at=now(),reason=excluded.reason;
