-- Remove full-row candidate service request serialization from admin RPC audit payloads.
-- The generic audit trigger already records a privacy-minimized snapshot.
begin;

do $patch_service_audit$
declare
  v_def text;
  v_new text;
  v_old_fields text := 'jsonb_build_object(''id'',v_old.id,''service_type'',v_old.service_type,''request_status'',v_old.request_status,''payment_status'',v_old.payment_status,''deliverable_status'',v_old.deliverable_status,''delivered_at'',v_old.delivered_at,''delivered_by'',v_old.delivered_by)';
  v_new_fields text := 'jsonb_build_object(''id'',r.id,''service_type'',r.service_type,''request_status'',r.request_status,''payment_status'',r.payment_status,''deliverable_status'',r.deliverable_status,''delivered_at'',r.delivered_at,''delivered_by'',r.delivered_by)';
begin
  v_def := pg_get_functiondef('public.admin_complete_service_request_with_deliverable(uuid,text,uuid,uuid)'::regprocedure);
  v_new := replace(v_def, 'to_jsonb(r)', v_new_fields);
  v_new := replace(v_new, 'to_jsonb(v_old)', v_old_fields);
  if v_new = v_def then raise exception 'service completion audit source drift'; end if;
  if position('to_jsonb(v_old)' in v_new)>0 or position('to_jsonb(r)' in v_new)>0 then
    raise exception 'service completion full-row audit remains';
  end if;
  execute v_new;

  v_def := pg_get_functiondef('public.admin_update_candidate_service_request(uuid,text,uuid)'::regprocedure);
  v_new := replace(v_def, 'to_jsonb(v_old)', v_old_fields);
  v_new := replace(v_new,
    '(select to_jsonb(r) from public.candidate_service_requests r where r.id = p_request_id)',
    '(select jsonb_build_object(''id'',r.id,''service_type'',r.service_type,''request_status'',r.request_status,''payment_status'',r.payment_status,''deliverable_status'',r.deliverable_status,''delivered_at'',r.delivered_at,''delivered_by'',r.delivered_by) from public.candidate_service_requests r where r.id = p_request_id)'
  );
  if v_new = v_def then raise exception 'service status audit source drift'; end if;
  if position('to_jsonb(v_old)' in v_new)>0 or position('to_jsonb(r)' in v_new)>0 then
    raise exception 'service status full-row audit remains';
  end if;
  execute v_new;
end;
$patch_service_audit$;

commit;
