-- Remove the redundant documents SELECT policy created by the earlier compatibility layer.
-- The current documents_read_entitled_admin policy already enforces the same candidate gate,
-- while documents_admin continues to grant the administrator's intended access.
drop policy if exists documents_select_entitled on public.documents;
