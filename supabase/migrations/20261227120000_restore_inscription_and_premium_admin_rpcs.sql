-- Production remediation draft: restore missing inscription and premium-access RPCs.
-- This file is committed to the remediation branch only. It is NOT applied to Supabase.

-- Fail-closed Premium product catalogue. No document is eligible until mapped.
create table if not exists public.premium_product_documents (
  service_code text not null check (service_code in ('coffre_fort','guides_premium')),
  document_id uuid not null references public.documents(id) on delete cascade,
  active boolean not null default true,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (service_code, document_id)
);
alter table public.premium_product_documents enable row level security;
revoke all on public.premium_product_documents from public, anon, authenticated;
grant select, insert, update, delete on public.premium_product_documents to service_role;

create table if not exists public.premium_access_payment_links (
  payment_id uuid not null references public.payments(id) on delete restrict,
  user_id uuid not null references public.profiles(id) on delete cascade,
  document_id uuid not null references public.documents(id) on delete cascade,
  service_code text not null check (service_code in ('coffre_fort','guides_premium')),
  granted_by uuid not null references public.profiles(id),
  granted_at timestamptz not null default now(),
  primary key (payment_id, document_id)
);
alter table public.premium_access_payment_links enable row level security;
revoke all on public.premium_access_payment_links from public, anon, authenticated;
grant select, insert, update, delete on public.premium_access_payment_links to service_role;

create or replace function public.admin_update_candidate_inscription(
  p_inscription_id uuid,
  p_status text,
  p_admin_note text,
  p_tuition_due integer,
  p_registration_fee integer,
  p_admin_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_old public.inscriptions%rowtype;
  v_new public.inscriptions%rowtype;
  v_paid numeric := 0;
begin
  if p_admin_id is null
     or not exists (
       select 1 from public.profiles
       where id = p_admin_id and role = 'admin'
     ) then
    raise exception 'admin_required' using errcode = '42501';
  end if;

  if p_status not in ('approved','rejected','pending') then
    raise exception 'invalid_inscription_status' using errcode = '22023';
  end if;

  select * into v_old
  from public.inscriptions
  where id = p_inscription_id
  for update;

  if not found then
    raise exception 'inscription_not_found' using errcode = 'P0002';
  end if;

  if v_old.status = 'approved' and p_status <> 'approved' then
    raise exception 'approved_inscription_cannot_be_reopened' using errcode = '55000';
  end if;

  if p_status = 'approved' then
    if p_tuition_due is null or p_tuition_due <= 0
       or p_registration_fee is null or p_registration_fee < 0 then
      raise exception 'invalid_inscription_amounts' using errcode = '22023';
    end if;

    if not exists (
      select 1
      from public.payments p
      where p.user_id = v_old.user_id
        and p.inscription_id = p_inscription_id
        and p.payment_type = 'inscription'
        and p.status = 'confirmed'
        and p.verified_at is not null
      group by p.user_id
      having sum(p.amount) >= p_registration_fee
    ) then
      raise exception 'registration_payment_not_confirmed' using errcode = '55000';
    end if;
  end if;

  perform set_config('app.audit_actor',p_admin_id::text,true);

  update public.inscriptions
  set status = p_status,
      admin_note = nullif(left(btrim(coalesce(p_admin_note,'')),500),''),
      tuition_due = case when p_status = 'approved' then p_tuition_due else tuition_due end,
      registration_fee = case when p_status = 'approved' then p_registration_fee else registration_fee end,
      approved_by = case when p_status = 'approved' then p_admin_id else null end,
      approved_at = case when p_status = 'approved' then clock_timestamp() else null end,
      updated_at = clock_timestamp()
  where id = p_inscription_id
  returning * into v_new;

  -- The inscriptions_audit_log trigger writes the atomic audit entry.

  return jsonb_build_object(
    'ok', true,
    'inscription_id', p_inscription_id,
    'status', v_new.status,
    'approved_at', v_new.approved_at
  );
end;
$function$;

revoke all on function public.admin_update_candidate_inscription(uuid,text,text,integer,integer,uuid)
  from public, anon, authenticated;
grant execute on function public.admin_update_candidate_inscription(uuid,text,text,integer,integer,uuid)
  to service_role;


create or replace function public.admin_grant_premium_access(
  p_payment_id uuid,
  p_document_id uuid,
  p_admin_id uuid,
  p_expires_at timestamptz default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_payment public.payments%rowtype;
  v_document public.documents%rowtype;
  v_old public.premium_access%rowtype;
  v_new public.premium_access%rowtype;
  v_code text;
begin
  if p_admin_id is null
     or not exists (
       select 1 from public.profiles
       where id = p_admin_id and role = 'admin'
     ) then
    raise exception 'admin_required' using errcode = '42501';
  end if;
  if p_expires_at is not null and p_expires_at <= now() then
    raise exception 'premium_expiry_must_be_future' using errcode = '22023';
  end if;

  select * into v_payment
  from public.payments
  where id = p_payment_id
  for update;

  if not found or v_payment.status <> 'confirmed'
     or v_payment.verified_at is null then
    raise exception 'payment_not_confirmed' using errcode = '55000';
  end if;

  if v_payment.payment_type not in ('coffre_fort','guides_premium')
     or v_payment.service_code is distinct from v_payment.payment_type
     or (v_payment.payment_type = 'coffre_fort' and v_payment.amount <> 1000)
     or (v_payment.payment_type = 'guides_premium' and v_payment.amount <> 5000) then
    raise exception 'payment_not_premium' using errcode = '22023';
  end if;

  select * into v_document
  from public.documents
  where id = p_document_id
  for share;

  if not found or not v_document.is_premium then
    raise exception 'premium_document_required' using errcode = '22023';
  end if;
  if not exists(select 1 from public.profiles pr where pr.id=v_payment.user_id
    and pr.role='candidate' and pr.access_mode='active') then
    raise exception 'premium_candidate_not_active' using errcode='55000';
  end if;
  v_code := v_payment.payment_type;
  if not exists(select 1 from public.premium_product_documents m
    where m.service_code=v_code and m.document_id=p_document_id and m.active) then
    raise exception 'premium_document_not_in_product' using errcode = '42501';
  end if;

   select * into v_old
  from public.premium_access
  where user_id = v_payment.user_id
    and document_id = p_document_id
  for update;

  insert into public.premium_access(user_id,document_id,active,expires_at)
  values(v_payment.user_id,p_document_id,true,p_expires_at)
  on conflict(user_id,document_id)
  do update set active = true, expires_at = excluded.expires_at
  returning * into v_new;

  insert into public.premium_access_payment_links(payment_id,user_id,document_id,service_code,granted_by)
  values(p_payment_id,v_payment.user_id,p_document_id,v_code,p_admin_id)
  on conflict(payment_id,document_id) do nothing;

  insert into public.admin_audit_log(
    table_name, record_id, action, actor_user_id, old_data, new_data
  ) values (
    'premium_access', v_new.id::text, 'UPDATE', p_admin_id,
    case when v_old.id is null then null else jsonb_build_object('active',v_old.active,'expires_at',v_old.expires_at) end,
    jsonb_build_object('active',v_new.active,'expires_at',v_new.expires_at,
      'payment_id',p_payment_id,'service_code',v_code)
  );

  return jsonb_build_object(
    'ok', true,
    'user_id', v_new.user_id,
    'document_id', v_new.document_id,
    'active', v_new.active,
    'expires_at', v_new.expires_at
  );
end;
$function$;

revoke all on function public.admin_grant_premium_access(uuid,uuid,uuid,timestamptz)
  from public, anon, authenticated;
grant execute on function public.admin_grant_premium_access(uuid,uuid,uuid,timestamptz)
  to service_role;


-- Align non-premium document reads with the 10,000 / 20,000 F CFA
-- partial/full access policy. Premium documents remain governed by their
-- individual premium_access entitlement, independently of tuition tier.
drop policy if exists documents_read_entitled_admin on public.documents;
create policy documents_read_entitled_admin
on public.documents
for select
to authenticated
using (
  (select private.is_admin())
  or exists (
    select 1
    from public.profiles pr
    where pr.id = (select auth.uid())
      and (
        pr.role <> 'candidate'
        or (
          pr.access_mode = 'active'
          and (
            (
              not documents.is_premium
              and (select private.candidate_can_access_content_level(documents.access_level))
            )
            or (
              documents.is_premium
              and exists (
                select 1
                from public.premium_access pa
                where pa.document_id = documents.id
                  and pa.user_id = (select auth.uid())
                  and pa.active
                  and (pa.expires_at is null or pa.expires_at > now())
              )
            )
          )
        )
      )
  )
);
