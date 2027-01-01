alter table public.daily_exercises drop constraint if exists daily_exercises_subject_check;
alter table public.daily_exercises
  add constraint daily_exercises_subject_check
  check (subject = any (array[
    'logique','sgfp','psychopedagogie','opaj','mise_au_net','culture_generale',
    'francais','mathematiques','biologie','ecm','tests_psychotechnique'
  ]::text[])) not valid;
alter table public.daily_exercises validate constraint daily_exercises_subject_check;

create or replace function public.admin_upsert_daily_exercise(
  p_exercise_id text,p_exercise_date date,p_subject text,p_title text,p_question text,
  p_options jsonb,p_answer_index smallint,p_explanation text,p_position integer,
  p_is_published boolean,p_admin_id uuid
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_old jsonb;
  v_options_count integer;
  v_invalid_options integer;
begin
  if p_admin_id is null or not exists(
    select 1 from public.profiles where id=p_admin_id and role='admin'
  ) then
    raise exception 'admin_required' using errcode='42501';
  end if;
  if p_subject is null or p_subject not in (
      'logique','sgfp','psychopedagogie','opaj','mise_au_net','culture_generale',
      'francais','mathematiques','biologie','ecm','tests_psychotechnique'
    )
    or p_exercise_id is null or char_length(p_exercise_id) not between 1 and 120
    or char_length(btrim(coalesce(p_title,''))) not between 3 and 180
    or char_length(btrim(coalesce(p_question,''))) not between 5 and 4000
    or jsonb_typeof(p_options) is distinct from 'array'
    or p_answer_index is null or p_answer_index not between 0 and 3
    or char_length(btrim(coalesce(p_explanation,''))) not between 3 and 5000
    or coalesce(p_position,0)<0 then
    raise exception 'invalid_daily_exercise' using errcode='22023';
  end if;
  select count(*) into v_options_count from jsonb_array_elements(p_options);
  select count(*) into v_invalid_options
  from jsonb_array_elements_text(p_options) as option(value)
  where char_length(btrim(coalesce(option.value,''))) not between 1 and 500;
  if v_options_count<>4 or v_invalid_options>0 then
    raise exception 'invalid_daily_exercise_options' using errcode='22023';
  end if;

  select to_jsonb(e) into v_old
  from public.daily_exercises e where e.id=p_exercise_id for update;

  insert into public.daily_exercises(
    id,exercise_date,subject,title,question,options,answer_index,
    explanation,position,is_published,created_by
  ) values(
    p_exercise_id,coalesce(p_exercise_date,current_date),p_subject,
    left(btrim(p_title),180),btrim(p_question),p_options,p_answer_index,
    btrim(p_explanation),coalesce(p_position,0),coalesce(p_is_published,false),p_admin_id
  )
  on conflict(id) do update set
    exercise_date=excluded.exercise_date,subject=excluded.subject,title=excluded.title,
    question=excluded.question,options=excluded.options,answer_index=excluded.answer_index,
    explanation=excluded.explanation,position=excluded.position,
    is_published=excluded.is_published,updated_at=clock_timestamp();

  insert into public.admin_audit_log(table_name,record_id,action,actor_user_id,old_data,new_data)
  values('daily_exercises',p_exercise_id,
    case when v_old is null then 'created' else 'updated' end,p_admin_id,v_old,
    (select to_jsonb(e) from public.daily_exercises e where e.id=p_exercise_id));
  return p_exercise_id;
end;
$function$;
revoke all on function public.admin_upsert_daily_exercise(text,date,text,text,text,jsonb,smallint,text,integer,boolean,uuid)
  from public,anon,authenticated;
grant execute on function public.admin_upsert_daily_exercise(text,date,text,text,text,jsonb,smallint,text,integer,boolean,uuid)
  to service_role;
