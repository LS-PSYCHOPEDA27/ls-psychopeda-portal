-- Supply the service-only finance-role lookup required by the payment Edge Function.
-- PRODUCTION already has this helper; TEST receives it only when absent.
begin;

do $migration$
begin
  if to_regprocedure('public.has_finance_agent_access(uuid)') is null then
    execute $function$
      create function public.has_finance_agent_access(p_user_id uuid)
      returns boolean
      language sql
      stable
      security definer
      set search_path = ''
      as $body$
        select exists (
          select 1
          from public.profiles p
          where p.id = p_user_id
            and (
              p.role in ('admin', 'finance_agent')
              or coalesce(to_jsonb(p)->'roles', '[]'::jsonb) ? 'finance_agent'
            )
        );
      $body$;
    $function$;
    execute 'revoke all on function public.has_finance_agent_access(uuid) from public, anon, authenticated';
    execute 'grant execute on function public.has_finance_agent_access(uuid) to service_role';
  end if;
end;
$migration$;

commit;
