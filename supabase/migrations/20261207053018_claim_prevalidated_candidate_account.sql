create or replace function public.claim_candidate_pre_registration()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_phone text;
  v_registration_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Authentification requise.';
  end if;

  v_phone := auth.jwt() ->> 'phone';
  if v_phone is null or v_phone !~ '^\+225[0-9]{10}$' then
    raise exception 'Numéro ivoirien vérifié requis.';
  end if;

  update public.candidate_pre_registrations
     set auth_user_id = auth.uid(),
         account_claimed_at = coalesce(account_claimed_at, now()),
         registration_validation_status = 'claimed',
         updated_at = now()
   where phone = v_phone
     and auth_user_id is null
     and registration_validation_status = 'prevalidated'
  returning id into v_registration_id;

  if v_registration_id is null then
    return jsonb_build_object('claimed', false);
  end if;

  return jsonb_build_object('claimed', true);
end;
$function$;

revoke all on function public.claim_candidate_pre_registration() from public, anon;
grant execute on function public.claim_candidate_pre_registration() to authenticated;