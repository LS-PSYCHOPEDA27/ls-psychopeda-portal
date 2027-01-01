-- Align the candidate access-mode RPC with the optional multi-role profile schema.
-- The profile audit trigger writes the privacy-minimized audit record exactly once.
begin;

create or replace function public.admin_set_candidate_access_mode(
  p_candidate_id uuid,
  p_access_mode text,
  p_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_admin_id uuid := (select auth.uid());
  v_old public.profiles%rowtype;
  v_new public.profiles%rowtype;
  v_reason text := left(btrim(coalesce(p_reason, '')), 500);
begin
  if v_admin_id is null or not private.has_profile_role(v_admin_id, 'admin') then
    raise exception 'admin_required' using errcode = '42501';
  end if;

  if p_access_mode is null or p_access_mode not in ('active', 'veille') then
    raise exception 'invalid_access_mode' using errcode = '22023';
  end if;

  if p_access_mode = 'veille' and char_length(v_reason) < 5 then
    raise exception 'access_reason_required' using errcode = '22023';
  end if;

  select * into v_old
  from public.profiles
  where id = p_candidate_id
    and private.has_profile_role(id, 'candidate')
  for update;

  if not found then
    raise exception 'candidate_not_found' using errcode = 'P0002';
  end if;

  update public.profiles
  set access_mode = p_access_mode,
      access_mode_reason = case when p_access_mode = 'veille' then v_reason else null end
  where id = p_candidate_id
  returning * into v_new;

  -- profiles_audit_log records only approved, privacy-minimized profile fields.
  return jsonb_build_object(
    'candidate_id', v_new.id,
    'access_mode', v_new.access_mode,
    'access_mode_reason', v_new.access_mode_reason,
    'updated_at', clock_timestamp()
  );
end;
$function$;

revoke all on function public.admin_set_candidate_access_mode(uuid,text,text)
  from public, anon;
grant execute on function public.admin_set_candidate_access_mode(uuid,text,text)
  to authenticated, service_role;

commit;
