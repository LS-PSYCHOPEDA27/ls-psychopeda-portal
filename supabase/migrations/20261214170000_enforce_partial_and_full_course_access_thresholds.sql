-- Enforce the established LS-PSYCHOPEDA access tiers at the database boundary.
-- Free: authenticated active candidate profile.
-- Partial: approved inscription + >= 10,000 XOF confirmed tuition.
-- Full: approved inscription + >= 20,000 XOF confirmed tuition.
-- Pending/rejected payments never contribute to the confirmed tuition snapshot.

create or replace function private.candidate_can_access_content_level(p_access_level text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.profiles pr
    where pr.id = (select auth.uid())
      and pr.role = 'candidate'
      and pr.access_mode = 'active'
      and case lower(coalesce(p_access_level, ''))
        when 'free' then true
        when 'partial' then
          exists (
            select 1 from public.inscriptions i
            where i.user_id = pr.id and i.status = 'approved'
          )
          and exists (
            select 1 from private.get_tuition_snapshot(pr.id) s
            where s.confirmed_tuition_total >= 10000
          )
        when 'full' then
          exists (
            select 1 from public.inscriptions i
            where i.user_id = pr.id and i.status = 'approved'
          )
          and exists (
            select 1 from private.get_tuition_snapshot(pr.id) s
            where s.confirmed_tuition_total >= 20000
          )
        else false
      end
  );
$function$;

revoke all on function private.candidate_can_access_content_level(text) from public, anon;
grant execute on function private.candidate_can_access_content_level(text) to authenticated;

drop policy if exists courses_read_paid_candidates_or_admin on public.courses;
create policy courses_read_paid_candidates_or_admin
on public.courses
for select
to authenticated
using (
  (select private.is_admin())
  or (
    is_published
    and (select private.candidate_can_access_content_level(access_level))
  )
);

drop policy if exists lessons_read_paid_candidates_or_admin on public.lessons;
create policy lessons_read_paid_candidates_or_admin
on public.lessons
for select
to authenticated
using (
  (select private.is_admin())
  or (
    is_published
    and exists (
      select 1
      from public.courses c
      where c.id = lessons.course_id
        and c.is_published
        and private.candidate_can_access_content_level(c.access_level)
    )
    and (select private.candidate_can_access_content_level(lessons.access_level))
  )
);
