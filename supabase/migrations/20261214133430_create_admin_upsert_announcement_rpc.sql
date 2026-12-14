-- Restore the RPC used by the deployed admin-upsert-announcement Edge Function.
-- PROD has legacy NOT NULL columns content/published alongside body/is_published.
-- TEST has the newer schema only. Use dynamic SQL so both environments remain compatible.

create or replace function public.admin_upsert_announcement(
  p_announcement_id uuid,
  p_title text,
  p_body text,
  p_audience text,
  p_is_published boolean,
  p_publish_at timestamptz,
  p_expires_at timestamptz,
  p_admin_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_id uuid;
  v_old jsonb := null;
  v_new jsonb;
  v_action text;
  v_publish_at timestamptz := coalesce(p_publish_at, now());
  v_is_published boolean := coalesce(p_is_published, false);
  v_has_legacy_columns boolean;
begin
  if p_admin_id is null or not exists (
    select 1 from public.profiles p where p.id = p_admin_id and p.role = 'admin'
  ) then
    raise exception 'admin_required';
  end if;

  if length(btrim(coalesce(p_title, ''))) not between 3 and 180 then
    raise exception 'invalid_title';
  end if;
  if length(btrim(coalesce(p_body, ''))) not between 3 and 8000 then
    raise exception 'invalid_body';
  end if;
  if p_audience is null or p_audience not in ('all', 'candidates') then
    raise exception 'invalid_audience';
  end if;
  if p_expires_at is not null and p_expires_at <= v_publish_at then
    raise exception 'invalid_expiry';
  end if;

  select
    exists (
      select 1 from information_schema.columns
      where table_schema='public' and table_name='announcements' and column_name='content'
    )
    and exists (
      select 1 from information_schema.columns
      where table_schema='public' and table_name='announcements' and column_name='published'
    )
  into v_has_legacy_columns;

  if p_announcement_id is null then
    if v_has_legacy_columns then
      execute
        'insert into public.announcements(title,content,body,published,audience,is_published,publish_at,expires_at,created_by)
         values($1,$2,$2,$3,$4,$3,$5,$6,$7) returning id'
      into v_id
      using btrim(p_title), btrim(p_body), v_is_published, p_audience, v_publish_at, p_expires_at, p_admin_id;
    else
      insert into public.announcements(title,body,audience,is_published,publish_at,expires_at,created_by)
      values(btrim(p_title),btrim(p_body),p_audience,v_is_published,v_publish_at,p_expires_at,p_admin_id)
      returning id into v_id;
    end if;
    v_action := 'INSERT';
  else
    select to_jsonb(a) into v_old
    from public.announcements a
    where a.id = p_announcement_id
    for update;

    if not found then
      raise exception 'announcement_not_found';
    end if;

    if v_has_legacy_columns then
      execute
        'update public.announcements
         set title=$1,content=$2,body=$2,published=$3,audience=$4,is_published=$3,
             publish_at=$5,expires_at=$6,updated_at=now()
         where id=$7 returning id'
      into v_id
      using btrim(p_title), btrim(p_body), v_is_published, p_audience, v_publish_at, p_expires_at, p_announcement_id;
    else
      update public.announcements
      set title=btrim(p_title),
          body=btrim(p_body),
          audience=p_audience,
          is_published=v_is_published,
          publish_at=v_publish_at,
          expires_at=p_expires_at,
          updated_at=now()
      where id=p_announcement_id
      returning id into v_id;
    end if;
    v_action := 'UPDATE';
  end if;

  select to_jsonb(a) into v_new
  from public.announcements a
  where a.id = v_id;

  insert into public.admin_audit_log(
    table_name, record_id, action, actor_user_id, old_data, new_data
  )
  values(
    'announcements', v_id::text, v_action, p_admin_id, v_old, v_new
  );

  return v_id;
end;
$function$;

revoke execute on function public.admin_upsert_announcement(uuid,text,text,text,boolean,timestamptz,timestamptz,uuid)
  from public, anon, authenticated;
grant execute on function public.admin_upsert_announcement(uuid,text,text,text,boolean,timestamptz,timestamptz,uuid)
  to service_role;
