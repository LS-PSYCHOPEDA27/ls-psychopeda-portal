-- AÏKPA production correction: retain official source URL and fit the existing announcement RPC limit.
create or replace function public.admin_publish_info_article(
  p_article_id uuid,
  p_admin_id uuid,
  p_audience text default 'all',
  p_publish_at timestamptz default now(),
  p_expires_at timestamptz default null
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_article public.info_articles%rowtype;
  v_last_decision text;
  v_source_trust text;
  v_source_active boolean;
  v_source_url text;
  v_announcement_id uuid;
  v_body text;
  v_source_suffix text;
begin
  if p_admin_id is null
     or not exists (select 1 from public.profiles p where p.id = p_admin_id and p.role = 'admin') then
    raise insufficient_privilege using message = 'admin_required';
  end if;
  if p_audience is null or p_audience not in ('all','candidates') then
    raise exception 'invalid_audience';
  end if;
  if p_publish_at is null or (p_expires_at is not null and p_expires_at <= p_publish_at) then
    raise exception 'invalid_publication_dates';
  end if;

  select * into v_article from public.info_articles where id = p_article_id for update;
  if not found then raise exception 'article_not_found'; end if;
  if v_article.status <> 'validated' then raise exception 'human_validation_required'; end if;

  select r.decision into v_last_decision
    from public.info_reviews r where r.article_id = p_article_id
   order by r.created_at desc, r.id desc limit 1;
  if v_last_decision is distinct from 'validated' then raise exception 'latest_review_not_validated'; end if;
  if exists (select 1 from public.info_publications p where p.article_id = p_article_id) then
    raise exception 'article_already_published';
  end if;
  if v_article.source_id is null then raise exception 'source_reference_required'; end if;

  select s.trust_level, s.is_active, s.url
    into v_source_trust, v_source_active, v_source_url
    from public.info_sources s where s.id = v_article.source_id;
  if not found or v_source_active is distinct from true
     or v_source_trust not in ('official','verified') then
    raise exception 'source_not_verified';
  end if;

  v_source_url := nullif(btrim(coalesce(v_article.source_url, v_source_url, '')), '');
  if v_source_url is null or v_source_url !~* '^https://[^[:space:]]+$' then
    raise exception 'official_source_url_required';
  end if;
  if char_length(v_source_url) > 2000 then raise exception 'official_source_url_too_long'; end if;

  v_body := coalesce(
    nullif(btrim(coalesce(v_article.summary,'')), ''),
    nullif(btrim(coalesce(v_article.content,'')), '')
  );
  if v_body is null or char_length(v_body) < 3 then raise exception 'article_content_required'; end if;

  v_source_suffix := E'\n\nSource officielle : ' || v_source_url;
  v_body := left(v_body, 8000 - char_length(v_source_suffix)) || v_source_suffix;

  select public.admin_upsert_announcement(
    null, v_article.title, v_body, p_audience, true, p_publish_at, p_expires_at, p_admin_id
  ) into v_announcement_id;

  insert into public.info_publications(article_id,announcement_id,published_by,published_at,status)
  values(p_article_id,v_announcement_id,p_admin_id,now(),'published');
  update public.info_articles set status='published',updated_at=now() where id=p_article_id;
  return v_announcement_id;
end;
$$;

revoke all on function public.admin_publish_info_article(uuid,uuid,text,timestamptz,timestamptz)
  from public, anon, authenticated;
grant execute on function public.admin_publish_info_article(uuid,uuid,text,timestamptz,timestamptz)
  to service_role;
