-- Keep candidate profile metadata in sync with the email-only self-signup flow.
-- This migration is also applied to the official PRODUCTION Supabase project.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.profiles(id, email, display_name, phone, concours)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'display_name', new.raw_user_meta_data ->> 'full_name', ''),
    new.phone,
    nullif(new.raw_user_meta_data ->> 'concours', '')
  )
  on conflict (id) do update
    set email = coalesce(excluded.email, public.profiles.email),
        display_name = coalesce(nullif(excluded.display_name, ''), public.profiles.display_name),
        phone = coalesce(excluded.phone, public.profiles.phone),
        concours = coalesce(excluded.concours, public.profiles.concours);
  return new;
end;
$function$;
