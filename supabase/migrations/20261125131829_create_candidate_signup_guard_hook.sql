
create or replace function public.hook_restrict_candidate_signup(event jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  candidate_phone text;
  candidate_is_eligible boolean;
begin
  candidate_phone := event #>> '{user,phone}';

  if candidate_phone is null or candidate_phone !~ '^\+225[0-9]{10}$' then
    return jsonb_build_object(
      'error', jsonb_build_object(
        'http_code', 403,
        'message', 'Inscription refusée : veuillez utiliser le numéro de téléphone ivoirien validé lors de votre préinscription.'
      )
    );
  end if;

  select exists (
    select 1
    from public.candidate_pre_registrations c
    where c.phone = candidate_phone
      and c.registration_validation_status = 'prevalidated'
      and c.auth_user_id is null
  ) into candidate_is_eligible;

  if not candidate_is_eligible then
    return jsonb_build_object(
      'error', jsonb_build_object(
        'http_code', 403,
        'message', 'Aucun dossier prévalidé et disponible ne correspond à ce numéro. Veuillez contacter LS-PSYCHOPEDA.'
      )
    );
  end if;

  return '{}'::jsonb;
end;
$function$;

revoke all on function public.hook_restrict_candidate_signup(jsonb) from public;
revoke all on function public.hook_restrict_candidate_signup(jsonb) from anon;
revoke all on function public.hook_restrict_candidate_signup(jsonb) from authenticated;
grant execute on function public.hook_restrict_candidate_signup(jsonb) to supabase_auth_admin;
