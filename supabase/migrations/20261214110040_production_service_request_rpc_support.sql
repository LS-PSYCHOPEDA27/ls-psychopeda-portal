create or replace function public.consume_payment_rate_limit(p_scope text, p_key_hash text, p_window_seconds integer, p_limit integer)
returns table(allowed boolean, hits integer, retry_after_seconds integer)
language plpgsql
security definer
set search_path to ''
as $function$
declare v_start timestamptz; v_hits integer;
begin
 if p_scope not in ('create_payment','diagnostic','status','callback')
 or p_key_hash !~ '^[0-9a-f]{64}$' or p_window_seconds not between 1 and 86400
 or p_limit not between 1 and 1000 then raise exception 'invalid rate limit arguments' using errcode='22023'; end if;
 v_start:=to_timestamp(floor(extract(epoch from clock_timestamp())/p_window_seconds)*p_window_seconds);
 insert into public.payment_rate_limits(scope,key_hash,window_started_at,hit_count,updated_at)
 values(p_scope,p_key_hash,v_start,1,clock_timestamp())
 on conflict(scope,key_hash,window_started_at) do update
 set hit_count=public.payment_rate_limits.hit_count+1,updated_at=clock_timestamp()
 returning payment_rate_limits.hit_count into v_hits;
 return query select v_hits<=p_limit,v_hits,
 greatest(0,ceil(extract(epoch from (v_start+make_interval(secs=>p_window_seconds)-clock_timestamp())))::integer);
end $function$;

create or replace function public.admin_complete_service_request_with_deliverable(p_request_id uuid, p_deliverable_note text, p_document_id uuid, p_admin_id uuid)
returns boolean
language plpgsql
security definer
set search_path to ''
as $function$
declare v_old public.candidate_service_requests%rowtype; v_new jsonb; v_free_slot boolean:=false;
begin
  if p_admin_id is null or not exists(select 1 from public.profiles where id=p_admin_id and role='admin') then raise exception 'admin_required' using errcode='42501'; end if;
  if char_length(btrim(coalesce(p_deliverable_note,'')))<5 and p_document_id is null then raise exception 'deliverable_required' using errcode='22023'; end if;
  select * into v_old from public.candidate_service_requests where id=p_request_id for update;
  if not found then raise exception 'service_request_not_found' using errcode='P0002'; end if;
  if v_old.request_status in ('completed','cancelled') then raise exception 'service_request_already_closed' using errcode='55000'; end if;
  if v_old.payment_status<>'confirmed' and v_old.service_type='moteur_urgence' then
    select exists(select 1 from public.urgent_engine_reservations r where r.service_request_id=p_request_id and r.reservation_status in ('reserved','fulfilled')) into v_free_slot;
  end if;
  if v_old.payment_status<>'confirmed' and not v_free_slot then raise exception 'service_payment_or_free_slot_required' using errcode='55000'; end if;
  if p_document_id is not null and not exists(select 1 from public.documents d where d.id=p_document_id) then raise exception 'deliverable_document_not_found' using errcode='P0002'; end if;
  update public.candidate_service_requests set request_status='completed',deliverable_status='delivered',deliverable_note=nullif(btrim(p_deliverable_note),''),deliverable_document_id=p_document_id,delivered_at=clock_timestamp(),delivered_by=p_admin_id,updated_at=clock_timestamp() where id=p_request_id;
  select to_jsonb(r) into v_new from public.candidate_service_requests r where r.id=p_request_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data) values('candidate_service_requests',p_request_id::text,'completed_deliverable_delivered',p_admin_id,to_jsonb(v_old),v_new);
  return true;
end;$function$;

create or replace function public.admin_update_candidate_service_request(p_request_id uuid, p_request_status text, p_admin_id uuid)
returns boolean
language plpgsql
security definer
set search_path to ''
as $function$
declare v_old public.candidate_service_requests%rowtype;
begin
  if p_admin_id is null or not exists (select 1 from public.profiles where id = p_admin_id and role = 'admin') then
    raise exception 'admin_required' using errcode = '42501';
  end if;
  if p_request_status not in ('in_review','completed','cancelled') then
    raise exception 'invalid_request_status' using errcode = '22023';
  end if;
  select * into v_old from public.candidate_service_requests where id = p_request_id for update;
  if not found then raise exception 'service_request_not_found' using errcode = 'P0002'; end if;
  if v_old.request_status = p_request_status then return true; end if;
  if v_old.request_status in ('completed','cancelled') then
    raise exception 'service_request_already_closed' using errcode = '55000';
  end if;
  update public.candidate_service_requests set request_status = p_request_status, updated_at = clock_timestamp() where id = p_request_id;
  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values ('candidate_service_requests', p_request_id::text, p_request_status, p_admin_id, to_jsonb(v_old),
    (select to_jsonb(r) from public.candidate_service_requests r where r.id = p_request_id));
  return true;
end;
$function$;

revoke all on function public.consume_payment_rate_limit(text,text,integer,integer) from public, anon, authenticated;
revoke all on function public.admin_complete_service_request_with_deliverable(uuid,text,uuid,uuid) from public, anon, authenticated;
revoke all on function public.admin_update_candidate_service_request(uuid,text,uuid) from public, anon, authenticated;
grant execute on function public.consume_payment_rate_limit(text,text,integer,integer) to service_role;
grant execute on function public.admin_complete_service_request_with_deliverable(uuid,text,uuid,uuid) to service_role;
grant execute on function public.admin_update_candidate_service_request(uuid,text,uuid) to service_role;