-- Restrict payment verification to the trusted server-side Edge Function.
-- The Edge Function validates the caller's JWT and role. This wrapper is callable
-- only by service_role, validates p_admin_id again, then scopes auth.uid() locally.
begin;
do $migration$
declare v_return_type text;
begin
 select pg_get_function_result(p.oid) into v_return_type
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.proname='admin_verify_payment'
  and pg_get_function_identity_arguments(p.oid)='p_payment_id uuid, p_decision text, p_reason text, p_admin_id uuid'
 limit 1;
 drop function if exists public.admin_verify_payment(uuid,text,text,uuid);
 if v_return_type='boolean' then
  execute $ddl$
   create function public.admin_verify_payment(
    p_payment_id uuid,p_decision text,p_reason text,p_admin_id uuid
   ) returns boolean
   language plpgsql security definer set search_path=''
   as $body$
   begin
    if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role in ('admin','finance_agent')) then
     raise exception 'admin_role_required' using errcode='42501';
    end if;
    perform set_config('request.jwt.claim.sub',p_admin_id::text,true);
    return coalesce((private.admin_verify_payment_internal(p_payment_id,p_decision,p_reason,p_admin_id)->>'ok')::boolean,false);
   end;
   $body$
  $ddl$;
 else
  execute $ddl$
   create function public.admin_verify_payment(
    p_payment_id uuid,p_decision text,p_reason text,p_admin_id uuid
   ) returns jsonb
   language plpgsql security definer set search_path=''
   as $body$
   begin
    if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role in ('admin','finance_agent')) then
     raise exception 'admin_role_required' using errcode='42501';
    end if;
    perform set_config('request.jwt.claim.sub',p_admin_id::text,true);
    return private.admin_verify_payment_internal(p_payment_id,p_decision,p_reason,p_admin_id);
   end;
   $body$
  $ddl$;
 end if;
end;
$migration$;
revoke all on function public.admin_verify_payment(uuid,text,text,uuid) from public,anon,authenticated;
grant execute on function public.admin_verify_payment(uuid,text,text,uuid) to service_role;
revoke all on function private.admin_verify_payment_internal(uuid,text,text,uuid) from public,anon,authenticated;
grant execute on function private.admin_verify_payment_internal(uuid,text,text,uuid) to service_role;
commit;