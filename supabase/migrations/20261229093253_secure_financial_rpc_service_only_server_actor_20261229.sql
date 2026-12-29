begin;
do $repair$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.admin_verify_payment(uuid,text,text,uuid)'::regprocedure);
  if position('v_actor uuid := auth.uid();' in v_def)=0
     or position('if v_actor is null or p_admin_id is distinct from v_actor then' in v_def)=0
     or position('update public.payments' in v_def)=0 then
    raise exception 'admin_verify_payment_source_drift; manual review required';
  end if;
  v_new := replace(v_def,'v_actor uuid := auth.uid();','v_actor uuid := p_admin_id;');
  v_new := replace(v_new,'if v_actor is null or p_admin_id is distinct from v_actor then','if v_actor is null then');
  v_new := replace(v_new,'  update public.payments',
    '  perform set_config(''request.jwt.claim.sub'', v_actor::text, true);' || E'\n\n  update public.payments');
  if v_new=v_def or position('set_config(''request.jwt.claim.sub''' in v_new)=0 then
    raise exception 'admin_verify_payment_patch_failed';
  end if;
  execute v_new;
end;
$repair$;
revoke all on function public.admin_verify_payment(uuid,text,text,uuid) from public,anon,authenticated;
grant execute on function public.admin_verify_payment(uuid,text,text,uuid) to service_role;
commit;