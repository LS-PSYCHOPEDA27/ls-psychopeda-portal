-- The audit writer is a trigger-only SECURITY DEFINER function, never a public RPC.
revoke all on function public.write_admin_audit_log() from public, anon, authenticated;
