-- TEST/PRODUCTION parity: provide the candidate-code sequence where absent
-- and permanently retire the obsolete private payment verifier.
begin;

create sequence if not exists public.lsp27_candidate_number_seq
  as bigint
  start with 1
  increment by 1
  minvalue 1
  no maxvalue
  cache 1;

do $legacy_rpc$
begin
  if to_regprocedure('private.admin_verify_payment(uuid,text,text)') is not null then
    revoke all on function private.admin_verify_payment(uuid,text,text)
      from public, anon, authenticated, service_role;
  end if;
end;
$legacy_rpc$;

commit;
