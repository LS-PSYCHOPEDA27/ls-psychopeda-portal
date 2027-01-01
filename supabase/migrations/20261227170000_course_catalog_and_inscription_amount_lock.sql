-- Extend the course catalogue to the approved LS-PSYCHOPEDA tracks.
-- Existing rows were checked: PRODUCTION currently contains only subject=sgfp;
-- TEST contains no course rows.
alter table public.courses drop constraint if exists courses_subject_check;
alter table public.courses
  add constraint courses_subject_check
  check (subject = any (array[
    'logique','sgfp','psychopedagogie','opaj','mise_au_net','culture_generale',
    'francais','mathematiques','biologie','ecm','tests_psychotechnique'
  ]::text[])) not valid;
alter table public.courses validate constraint courses_subject_check;

create or replace function public.admin_upsert_course(
  p_course_id uuid,p_subject text,p_formation text,p_title text,p_description text,
  p_access_level text,p_is_published boolean,p_sort_order integer,p_admin_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare v_id uuid; v_old jsonb; v_new jsonb;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_subject is null or p_subject not in ('logique','sgfp','psychopedagogie','opaj','mise_au_net',
       'culture_generale','francais','mathematiques','biologie','ecm','tests_psychotechnique')
     or char_length(btrim(coalesce(p_formation,''))) not between 2 and 160
     or char_length(btrim(coalesce(p_title,''))) not between 3 and 180
     or p_access_level is null or p_access_level not in ('free','partial','full')
     or coalesce(p_sort_order,0)<0 then
    raise exception 'invalid_course' using errcode='22023';
  end if;
  if p_course_id is null then
    insert into public.courses(subject,formation,title,description,access_level,is_published,sort_order)
    values(p_subject,left(btrim(p_formation),160),left(btrim(p_title),180),
      nullif(btrim(coalesce(p_description,'')),''),p_access_level,coalesce(p_is_published,false),coalesce(p_sort_order,0))
    returning id into v_id;
    v_old:=null;
  else
    select jsonb_build_object('subject',c.subject,'formation',c.formation,'title',c.title,
      'access_level',c.access_level,'is_published',c.is_published,'sort_order',c.sort_order)
    into v_old from public.courses c where c.id=p_course_id for update;
    if not found then raise exception 'course_not_found' using errcode='P0002'; end if;
    update public.courses set subject=p_subject,formation=left(btrim(p_formation),160),
      title=left(btrim(p_title),180),description=nullif(btrim(coalesce(p_description,'')),''),
      access_level=p_access_level,is_published=coalesce(p_is_published,false),
      sort_order=coalesce(p_sort_order,0)
    where id=p_course_id returning id into v_id;
  end if;
  select jsonb_build_object('subject',c.subject,'formation',c.formation,'title',c.title,
    'access_level',c.access_level,'is_published',c.is_published,'sort_order',c.sort_order)
  into v_new from public.courses c where c.id=v_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('courses',v_id::text,case when p_course_id is null then 'created' else 'updated' end,p_admin_id,v_old,v_new);
  return v_id;
end;
$function$;
revoke all on function public.admin_upsert_course(uuid,text,text,text,text,text,boolean,integer,uuid)
  from public,anon,authenticated;
grant execute on function public.admin_upsert_course(uuid,text,text,text,text,text,boolean,integer,uuid)
  to service_role;

-- Once approved, tuition_due and registration_fee are immutable through the
-- ordinary inscription workflow. Any exceptional adjustment needs a separate,
-- explicitly audited adjustment operation.
create or replace function public.guard_approved_inscription_amounts()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if old.status='approved'
     and (new.tuition_due is distinct from old.tuition_due
       or new.registration_fee is distinct from old.registration_fee) then
    raise exception 'approved_inscription_amounts_locked' using errcode='55000';
  end if;
  return new;
end;
$function$;
revoke all on function public.guard_approved_inscription_amounts() from public,anon,authenticated;
drop trigger if exists inscriptions_guard_approved_amounts on public.inscriptions;
create trigger inscriptions_guard_approved_amounts
before update of tuition_due,registration_fee on public.inscriptions
for each row execute function public.guard_approved_inscription_amounts();
