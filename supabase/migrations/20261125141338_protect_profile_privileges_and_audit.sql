
create or replace function public.protect_profile_privileged_fields()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if not (select public.is_admin()) then
    if new.role is distinct from old.role then
      raise exception 'Modification du rôle interdite.';
    end if;
    if new.candidate_code is distinct from old.candidate_code then
      raise exception 'Modification de l’identifiant candidat interdite.';
    end if;
  end if;
  return new;
end;
$function$;

revoke execute on function public.protect_profile_privileged_fields() from public, anon, authenticated;

drop trigger if exists profiles_protect_privileged_fields on public.profiles;
create trigger profiles_protect_privileged_fields
before update on public.profiles
for each row execute function public.protect_profile_privileged_fields();

drop trigger if exists profiles_audit_log on public.profiles;
create trigger profiles_audit_log
after insert or update or delete on public.profiles
for each row execute function public.write_admin_audit_log();
