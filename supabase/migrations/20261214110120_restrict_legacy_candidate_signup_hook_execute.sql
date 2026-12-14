revoke execute on function public.hook_require_candidate_preregistration(jsonb) from public, anon, authenticated;
revoke execute on function public.hook_validate_candidate_preregistration(jsonb) from public, anon, authenticated;
grant execute on function public.hook_require_candidate_preregistration(jsonb) to supabase_auth_admin, service_role;
grant execute on function public.hook_validate_candidate_preregistration(jsonb) to supabase_auth_admin, service_role;