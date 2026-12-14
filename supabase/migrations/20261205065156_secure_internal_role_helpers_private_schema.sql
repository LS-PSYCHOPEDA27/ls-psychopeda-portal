
begin;

create schema if not exists private authorization postgres;

revoke all on schema private from public;
revoke all on schema private from anon;
grant usage on schema private to authenticated;
grant usage on schema private to service_role;

alter function public.is_admin() set schema private;
alter function public.is_finance_agent() set schema private;
alter function public.is_pedagogical_manager() set schema private;

revoke all on function private.is_admin() from public, anon;
revoke all on function private.is_finance_agent() from public, anon;
revoke all on function private.is_pedagogical_manager() from public, anon;

grant execute on function private.is_admin() to authenticated, service_role;
grant execute on function private.is_finance_agent() to authenticated, service_role;
grant execute on function private.is_pedagogical_manager() to authenticated, service_role;

comment on schema private is 'Non-API schema for internal security helper functions used by RLS policies.';
comment on function private.is_admin() is 'Internal RLS helper; SECURITY DEFINER with empty search_path; callable only by authenticated/service_role.';
comment on function private.is_finance_agent() is 'Internal RLS helper; SECURITY DEFINER with empty search_path; callable only by authenticated/service_role.';
comment on function private.is_pedagogical_manager() is 'Internal RLS helper; SECURITY DEFINER with empty search_path; callable only by authenticated/service_role.';

commit;
