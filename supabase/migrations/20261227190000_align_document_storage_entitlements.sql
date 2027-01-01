-- Close the document Storage read gap in both project bucket naming schemes.
drop policy if exists ls_premium_read_authorized on storage.objects;
drop policy if exists lsps_premium_documents_access on storage.objects;
drop policy if exists documents_storage_read_entitled on storage.objects;
create policy documents_storage_read_entitled
on storage.objects for select to authenticated
using (
  bucket_id in ('ls-ressources','ls-premium','premium-documents')
  and (
    (select private.is_admin())
    or exists (
      select 1 from public.documents d
      join public.profiles pr on pr.id=(select auth.uid())
      where d.storage_path=objects.name
        and pr.role='candidate'
        and pr.access_mode='active'
        and (
          (
            bucket_id in ('ls-ressources','premium-documents')
            and d.is_premium is false
            and (select private.candidate_can_access_content_level(d.access_level))
          )
          or
          (
            bucket_id in ('ls-premium','premium-documents')
            and d.is_premium is true
            and exists (
              select 1 from public.premium_access pa
              where pa.document_id=d.id
                and pa.user_id=(select auth.uid())
                and pa.active
                and (pa.expires_at is null or pa.expires_at>now())
            )
          )
        )
    )
  )
);

drop policy if exists documents_read_entitled_admin on public.documents;
create policy documents_read_entitled_admin
on public.documents for select to authenticated
using (
  (select private.is_admin())
  or exists (
    select 1 from public.profiles pr
    where pr.id=(select auth.uid())
      and pr.role='candidate'
      and pr.access_mode='active'
      and (
        (not documents.is_premium
          and (select private.candidate_can_access_content_level(documents.access_level)))
        or
        (documents.is_premium and exists(
          select 1 from public.premium_access pa
          where pa.document_id=documents.id and pa.user_id=(select auth.uid())
            and pa.active and (pa.expires_at is null or pa.expires_at>now())
        ))
      )
  )
);
