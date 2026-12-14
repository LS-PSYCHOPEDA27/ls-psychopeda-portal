-- Persist the candidate's selected competition track from Supabase Auth metadata.
-- The public signup form sends this value as user_metadata.concours.
-- No existing candidate data is backfilled or modified by this migration.

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.profiles(id, email, display_name, phone, concours)
  values(
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    new.phone,
    nullif(btrim(new.raw_user_meta_data ->> 'concours'), '')
  )
  on conflict(id) do update
    set phone = coalesce(excluded.phone, public.profiles.phone),
        email = coalesce(excluded.email, public.profiles.email),
        concours = coalesce(excluded.concours, public.profiles.concours);

  return new;
end;
$function$;

revoke execute on function public.handle_new_user() from public, anon, authenticated;
grant execute on function public.handle_new_user() to supabase_auth_admin, service_role;
