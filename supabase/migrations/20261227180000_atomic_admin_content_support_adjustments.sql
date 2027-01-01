-- Convert remaining administrative writes from best-effort REST + audit
-- into atomic SECURITY DEFINER RPCs. All RPCs validate the human admin and are
-- executable only by service_role from the authenticated Edge Functions.

-- Align the video and homework subject catalogues with course catalogue.
alter table public.video_library drop constraint if exists video_library_subject_check;
alter table public.video_library add constraint video_library_subject_check
  check (subject = any (array[
    'logique','sgfp','psychopedagogie','opaj','mise_au_net','culture_generale',
    'francais','mathematiques','biologie','ecm','tests_psychotechnique'
  ]::text[])) not valid;
alter table public.video_library validate constraint video_library_subject_check;

alter table public.homework_assignments drop constraint if exists homework_assignments_subject_check;
alter table public.homework_assignments add constraint homework_assignments_subject_check
  check (subject = any (array[
    'logique','sgfp','psychopedagogie','opaj','mise_au_net','culture_generale',
    'francais','mathematiques','biologie','ecm','tests_psychotechnique'
  ]::text[])) not valid;
alter table public.homework_assignments validate constraint homework_assignments_subject_check;

create or replace function public.admin_upsert_video(
  p_video_id uuid,p_title text,p_description text,p_subject text,p_formation text,
  p_content_type text,p_provider text,p_playback_url text,p_access_level text,
  p_is_published boolean,p_position integer,p_admin_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare v_id uuid; v_old jsonb; v_new jsonb; v_published boolean:=coalesce(p_is_published,false);
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if char_length(btrim(coalesce(p_title,''))) not between 3 and 180
     or p_subject is null or p_subject not in ('logique','sgfp','psychopedagogie','opaj','mise_au_net',
       'culture_generale','francais','mathematiques','biologie','ecm','tests_psychotechnique')
     or char_length(coalesce(p_description,''))>3000
     or char_length(coalesce(p_formation,''))>160
     or char_length(coalesce(p_playback_url,''))>2000
     or p_content_type is null or p_content_type not in ('cours','correction','methodologie','evaluation','rattrapage')
     or p_provider is null or p_provider not in ('unconfigured','self_hosted','youtube_unlisted','vimeo','other')
     or p_access_level is null or p_access_level not in ('free','partial','full')
     or coalesce(p_position,0)<0
     or (p_playback_url is not null and p_playback_url !~* '^https://')
     or (v_published and (p_provider='unconfigured' or nullif(btrim(coalesce(p_playback_url,'')),'') is null))
     or (p_access_level in ('partial','full') and char_length(btrim(coalesce(p_formation,'')))<2) then
    raise exception 'invalid_video' using errcode='22023';
  end if;
  if p_video_id is null then
    insert into public.video_library(title,description,subject,formation,content_type,provider,
      playback_url,access_level,is_published,position,created_by,updated_at)
    values(left(btrim(p_title),180),nullif(btrim(coalesce(p_description,'')),''),p_subject,
      nullif(btrim(coalesce(p_formation,'')),''),p_content_type,p_provider,
      nullif(btrim(coalesce(p_playback_url,'')),''),p_access_level,v_published,
      coalesce(p_position,0),p_admin_id,clock_timestamp())
    returning id into v_id;
    v_old:=null;
  else
    select jsonb_build_object('title',v.title,'subject',v.subject,'formation',v.formation,
      'content_type',v.content_type,'provider',v.provider,'access_level',v.access_level,
      'is_published',v.is_published,'position',v.position)
    into v_old from public.video_library v where v.id=p_video_id for update;
    if not found then raise exception 'video_not_found' using errcode='P0002'; end if;
    update public.video_library set title=left(btrim(p_title),180),
      description=nullif(btrim(coalesce(p_description,'')),''),subject=p_subject,
      formation=nullif(btrim(coalesce(p_formation,'')),''),content_type=p_content_type,
      provider=p_provider,playback_url=nullif(btrim(coalesce(p_playback_url,'')),''),
      access_level=p_access_level,is_published=v_published,position=coalesce(p_position,0),
      updated_at=clock_timestamp()
    where id=p_video_id returning id into v_id;
  end if;
  select jsonb_build_object('title',v.title,'subject',v.subject,'formation',v.formation,
    'content_type',v.content_type,'provider',v.provider,'access_level',v.access_level,
    'is_published',v.is_published,'position',v.position)
  into v_new from public.video_library v where v.id=v_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('video_library',v_id::text,case when p_video_id is null then 'created' else 'updated' end,
    p_admin_id,v_old,v_new);
  return v_id;
end;
$function$;

create or replace function public.admin_upsert_homework(
  p_assignment_id uuid,p_title text,p_instructions text,p_subject text,p_formation text,
  p_assignment_type text,p_due_at timestamptz,p_is_published boolean,p_admin_id uuid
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
  if char_length(btrim(coalesce(p_title,''))) not between 3 and 180
     or char_length(btrim(coalesce(p_instructions,''))) not between 3 and 12000
     or p_subject is null or p_subject not in ('logique','sgfp','psychopedagogie','opaj','mise_au_net',
       'culture_generale','francais','mathematiques','biologie','ecm','tests_psychotechnique')
     or char_length(btrim(coalesce(p_formation,''))) not between 2 and 160
     or p_assignment_type is null or p_assignment_type not in ('devoir','evaluation','examen_blanc','positionnement') then
    raise exception 'invalid_homework_assignment' using errcode='22023';
  end if;
  if p_assignment_id is null then
    insert into public.homework_assignments(title,instructions,subject,formation,assignment_type,
      due_at,is_published,created_by)
    values(left(btrim(p_title),180),btrim(p_instructions),p_subject,left(btrim(p_formation),160),
      p_assignment_type,p_due_at,coalesce(p_is_published,false),p_admin_id)
    returning id into v_id;
    v_old:=null;
  else
    select jsonb_build_object('title',h.title,'subject',h.subject,'formation',h.formation,
      'assignment_type',h.assignment_type,'due_at',h.due_at,'is_published',h.is_published)
    into v_old from public.homework_assignments h where h.id=p_assignment_id for update;
    if not found then raise exception 'homework_assignment_not_found' using errcode='P0002'; end if;
    update public.homework_assignments set title=left(btrim(p_title),180),
      instructions=btrim(p_instructions),subject=p_subject,formation=left(btrim(p_formation),160),
      assignment_type=p_assignment_type,due_at=p_due_at,is_published=coalesce(p_is_published,false)
    where id=p_assignment_id returning id into v_id;
  end if;
  select jsonb_build_object('title',h.title,'subject',h.subject,'formation',h.formation,
    'assignment_type',h.assignment_type,'due_at',h.due_at,'is_published',h.is_published)
  into v_new from public.homework_assignments h where h.id=v_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('homework_assignments',v_id::text,
    case when p_assignment_id is null then 'created' else 'updated' end,p_admin_id,v_old,v_new);
  return v_id;
end;
$function$;

create or replace function public.admin_return_homework_submission(
  p_submission_id uuid,p_feedback text,p_admin_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare v_old_status text;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if char_length(btrim(coalesce(p_feedback,''))) not between 5 and 5000 then
    raise exception 'invalid_homework_feedback' using errcode='22023';
  end if;
  select s.status into v_old_status from public.homework_submissions s
  where s.id=p_submission_id for update;
  if not found then raise exception 'homework_submission_not_found' using errcode='P0002'; end if;
  if v_old_status='returned' then raise exception 'homework_already_returned' using errcode='55000'; end if;
  if v_old_status not in ('submitted','received','in_correction') then
    raise exception 'invalid_homework_transition' using errcode='55000';
  end if;
  update public.homework_submissions set feedback=btrim(p_feedback),
    status='returned',returned_at=clock_timestamp() where id=p_submission_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('homework_submissions',p_submission_id::text,'feedback_returned',p_admin_id,
    jsonb_build_object('status',v_old_status),
    jsonb_build_object('status','returned','feedback_length',char_length(btrim(p_feedback))));
  return true;
end;
$function$;

create or replace function public.admin_update_support_ticket(
  p_ticket_id uuid,p_status text,p_message text,p_admin_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare v_old_status text; v_new_resolved_at timestamptz;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_status is null or p_status not in ('received','in_progress','waiting_candidate','resolved','closed')
     or char_length(coalesce(p_message,''))>5000 then
    raise exception 'invalid_support_ticket_update' using errcode='22023';
  end if;
  select t.status,t.resolved_at into v_old_status,v_new_resolved_at
  from public.support_tickets t where t.id=p_ticket_id for update;
  if not found then raise exception 'support_ticket_not_found' using errcode='P0002'; end if;
  if v_old_status='closed' and p_status<>'closed'
     or v_old_status='resolved' and p_status not in ('resolved','closed')
     or v_old_status='received' and p_status not in ('received','in_progress','waiting_candidate','resolved','closed')
     or v_old_status='in_progress' and p_status not in ('in_progress','waiting_candidate','resolved','closed')
     or v_old_status='waiting_candidate' and p_status not in ('waiting_candidate','in_progress','resolved','closed') then
    raise exception 'invalid_support_ticket_transition' using errcode='55000';
  end if;
  if p_status in ('resolved','closed') then
    v_new_resolved_at:=coalesce(v_new_resolved_at,clock_timestamp());
  end if;
  update public.support_tickets set status=p_status,resolved_at=v_new_resolved_at,
    updated_at=clock_timestamp() where id=p_ticket_id;
  if nullif(btrim(coalesce(p_message,'')),'') is not null then
    insert into public.support_ticket_messages(ticket_id,sender_id,sender_role,message)
    values(p_ticket_id,p_admin_id,'admin',btrim(p_message));
  end if;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('support_tickets',p_ticket_id::text,'status_'||p_status,p_admin_id,
    jsonb_build_object('status',v_old_status),
    jsonb_build_object('status',p_status,'reply_added',nullif(btrim(coalesce(p_message,'')),'') is not null,
      'reply_length',char_length(coalesce(p_message,''))));
  return true;
end;
$function$;

create or replace function public.admin_update_payment_adjustment(
  p_request_id uuid,p_status text,p_note text,p_resolution_reference text,p_admin_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare v_old public.payment_adjustment_requests%rowtype; v_new public.payment_adjustment_requests%rowtype;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_status is null or p_status not in ('approved','rejected','processed')
     or char_length(coalesce(p_note,''))>2000
     or char_length(coalesce(p_resolution_reference,''))>160 then
    raise exception 'invalid_adjustment_decision' using errcode='22023';
  end if;
  select * into v_old from public.payment_adjustment_requests
  where id=p_request_id for update;
  if not found then raise exception 'payment_adjustment_not_found' using errcode='P0002'; end if;
  if p_status in ('approved','rejected') and v_old.status<>'pending' then
    raise exception 'invalid_adjustment_transition' using errcode='55000';
  end if;
  if p_status='processed' and v_old.status<>'approved' then
    raise exception 'adjustment_must_be_approved_before_processing' using errcode='55000';
  end if;
  if p_status='rejected' and char_length(btrim(coalesce(p_note,'')))<5 then
    raise exception 'adjustment_rejection_note_required' using errcode='22023';
  end if;
  if p_status='processed' and (char_length(btrim(coalesce(p_note,'')))<5
     or char_length(btrim(coalesce(p_resolution_reference,'')))<3) then
    raise exception 'adjustment_resolution_required' using errcode='22023';
  end if;
  update public.payment_adjustment_requests set status=p_status,
    decision_note=case when p_status in ('approved','rejected') then nullif(btrim(p_note),'') else decision_note end,
    resolution_reference=case when p_status='processed' then btrim(p_resolution_reference) else resolution_reference end,
    resolution_note=case when p_status='processed' then btrim(p_note) else resolution_note end,
    decided_by=p_admin_id,decided_at=clock_timestamp(),updated_at=clock_timestamp()
  where id=p_request_id returning * into v_new;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('payment_adjustment_requests',p_request_id::text,p_status||'_adjustment',p_admin_id,
    jsonb_build_object('status',v_old.status,'adjustment_type',v_old.adjustment_type,
      'amount',v_old.amount,'resolution_reference',v_old.resolution_reference),
    jsonb_build_object('status',v_new.status,'adjustment_type',v_new.adjustment_type,
      'amount',v_new.amount,'resolution_reference',v_new.resolution_reference));
  return true;
end;
$function$;

revoke all on function public.admin_upsert_video(uuid,text,text,text,text,text,text,text,text,boolean,integer,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_upsert_homework(uuid,text,text,text,text,text,timestamptz,boolean,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_return_homework_submission(uuid,text,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_update_support_ticket(uuid,text,text,uuid)
  from public,anon,authenticated;
revoke all on function public.admin_update_payment_adjustment(uuid,text,text,text,uuid)
  from public,anon,authenticated;
grant execute on function public.admin_upsert_video(uuid,text,text,text,text,text,text,text,text,boolean,integer,uuid)
  to service_role;
grant execute on function public.admin_upsert_homework(uuid,text,text,text,text,text,timestamptz,boolean,uuid)
  to service_role;
grant execute on function public.admin_return_homework_submission(uuid,text,uuid)
  to service_role;
grant execute on function public.admin_update_support_ticket(uuid,text,text,uuid)
  to service_role;
grant execute on function public.admin_update_payment_adjustment(uuid,text,text,text,uuid)
  to service_role;
