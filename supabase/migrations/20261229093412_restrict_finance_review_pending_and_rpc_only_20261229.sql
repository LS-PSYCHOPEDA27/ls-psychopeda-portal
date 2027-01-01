begin;
drop policy if exists payments_admin on public.payments;
drop policy if exists payments_finance_update on public.payments;
drop policy if exists payments_finance_read on public.payments;
create policy payments_finance_pending_read on public.payments for select to authenticated
using ((select private.is_finance_agent()) and not (select private.is_admin()) and status='pending');
drop policy if exists ls_payment_proofs_authorized_read on storage.objects;
create policy ls_payment_proofs_authorized_read on storage.objects for select to authenticated
using (bucket_id='ls-payment-proofs' and (
  (storage.foldername(name))[1]=(select auth.uid())::text
  or (select private.is_admin())
  or ((select private.is_finance_agent()) and not (select private.is_admin())
      and exists(select 1 from public.payments p where p.proof_path=objects.name and p.status='pending'))
));
drop policy if exists diagnostic_proofs_authorized_read on storage.objects;
create policy diagnostic_proofs_authorized_read on storage.objects for select to authenticated
using (bucket_id='diagnostic-payment-proofs' and (
  (storage.foldername(name))[1]=(select auth.uid())::text
  or (select private.is_admin())
  or ((select private.is_finance_agent()) and not (select private.is_admin())
      and exists(select 1 from public.diagnostic_requests d where d.payment_proof_path=objects.name and d.payment_status='pending'))
));
commit;