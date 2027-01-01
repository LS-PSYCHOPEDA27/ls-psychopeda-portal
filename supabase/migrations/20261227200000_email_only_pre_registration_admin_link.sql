-- Email-only account claim for legacy pre-registrations.
-- The historical table has no email identity; linking therefore requires an
-- administrator's manual identity check after the candidate confirms email.

create table if not exists public.candidate_pre_registrations (
  id uuid primary key default gen_random_uuid(),
  full_name text not null check (char_length(btrim(full_name)) between 2 and 160),
  registration_paid_at date not null,
  registration_amount integer not null default 2000 check (registration_amount=2000),
  registration_validation_status text not null default 'prevalidated'
    check (registration_validation_status in ('prevalidated','claimed','cancelled')),
  validation_basis text not null,
  validated_by uuid not null references auth.users(id),
  validated_at timestamptz not null default now(),
  phone text unique,
  auth_user_id uuid unique references auth.users(id) on delete set null,
  account_claimed_at timestamptz,
  tuition_advance_amount integer not null default 0 check (tuition_advance_amount>=0),
  tuition_advance_paid_at date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  account_claimed_by uuid references public.profiles(id) on delete set null,
  constraint tuition_advance_pair_check check (
    (tuition_advance_amount=0 and tuition_advance_paid_at is null)
    or (tuition_advance_amount>0 and tuition_advance_paid_at is not null)
  )
);
alter table public.candidate_pre_registrations
  add column if not exists account_claimed_by uuid references public.profiles(id) on delete set null;
alter table public.candidate_pre_registrations enable row level security;
drop policy if exists candidate_pre_registrations_admin_only on public.candidate_pre_registrations;
create policy candidate_pre_registrations_admin_only
on public.candidate_pre_registrations for all to authenticated
using ((select private.is_admin()))
with check ((select private.is_admin()));
revoke all on public.candidate_pre_registrations from public,anon,authenticated;
grant select,insert,update,delete on public.candidate_pre_registrations to service_role;

-- Retire the legacy phone-JWT self-claim. It no longer links or changes records.
create or replace function public.claim_candidate_pre_registration()
returns jsonb
language sql
security invoker
set search_path = ''
as $function$
  select jsonb_build_object(
    'claimed',false,
    'manual_review_required',true,
    'message','Les anciens dossiers sont liés par un administrateur après vérification manuelle.'
  );
$function$;
revoke all on function public.claim_candidate_pre_registration() from public,anon;
grant execute on function public.claim_candidate_pre_registration() to authenticated;

create or replace function public.admin_link_candidate_pre_registration(
  p_registration_id uuid,
  p_candidate_user_id uuid,
  p_verification_note text,
  p_admin_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_registration public.candidate_pre_registrations%rowtype;
  v_email text;
  v_email_confirmed_at timestamptz;
  v_role text;
begin
  if p_admin_id is null or not exists(
    select 1 from public.profiles where id=p_admin_id and role='admin'
  ) then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_registration_id is null or p_candidate_user_id is null
     or char_length(btrim(coalesce(p_verification_note,''))) not between 10 and 500 then
    raise exception 'invalid_pre_registration_link' using errcode='22023';
  end if;

  select * into v_registration
  from public.candidate_pre_registrations
  where id=p_registration_id
  for update;
  if not found then
    raise exception 'pre_registration_not_found' using errcode='P0002';
  end if;

  if v_registration.registration_validation_status='claimed'
     and v_registration.auth_user_id=p_candidate_user_id then
    return jsonb_build_object('linked',true,'idempotent',true,
      'registration_id',p_registration_id,'candidate_user_id',p_candidate_user_id);
  end if;
  if v_registration.registration_validation_status<>'prevalidated'
     or v_registration.auth_user_id is not null then
    raise exception 'pre_registration_not_claimable' using errcode='55000';
  end if;

  select u.email,u.email_confirmed_at into v_email,v_email_confirmed_at
  from auth.users u where u.id=p_candidate_user_id;
  if not found or nullif(btrim(coalesce(v_email,'')),'') is null
     or v_email_confirmed_at is null then
    raise exception 'candidate_email_not_verified' using errcode='55000';
  end if;
  select pr.role into v_role from public.profiles pr where pr.id=p_candidate_user_id;
  if v_role is distinct from 'candidate' then
    raise exception 'candidate_profile_required' using errcode='42501';
  end if;
  if exists(select 1 from public.candidate_pre_registrations x
    where x.auth_user_id=p_candidate_user_id and x.id<>p_registration_id) then
    raise exception 'candidate_already_linked' using errcode='23505';
  end if;

  update public.candidate_pre_registrations
  set auth_user_id=p_candidate_user_id,
      account_claimed_at=clock_timestamp(),
      account_claimed_by=p_admin_id,
      registration_validation_status='claimed',
      updated_at=clock_timestamp()
  where id=p_registration_id;

  insert into public.admin_audit_log(
    table_name,record_id,action,actor_user_id,old_data,new_data
  ) values(
    'candidate_pre_registrations',p_registration_id::text,'email_account_linked',p_admin_id,
    jsonb_build_object('registration_validation_status',v_registration.registration_validation_status,
      'auth_user_id',v_registration.auth_user_id),
    jsonb_build_object('registration_validation_status','claimed',
      'auth_user_id',p_candidate_user_id,'account_claimed_by',p_admin_id,
      'verification_note',left(btrim(p_verification_note),500))
  );

  return jsonb_build_object('linked',true,'registration_id',p_registration_id,
    'candidate_user_id',p_candidate_user_id,'candidate_email',v_email);
end;
$function$;
revoke all on function public.admin_link_candidate_pre_registration(uuid,uuid,text,uuid)
  from public,anon,authenticated;
grant execute on function public.admin_link_candidate_pre_registration(uuid,uuid,text,uuid)
  to service_role;
