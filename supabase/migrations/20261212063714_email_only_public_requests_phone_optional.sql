ALTER TABLE public.candidate_service_requests
  ALTER COLUMN phone DROP NOT NULL;
ALTER TABLE public.candidate_service_requests
  DROP CONSTRAINT IF EXISTS candidate_service_requests_phone_check;
ALTER TABLE public.candidate_service_requests
  ADD CONSTRAINT candidate_service_requests_phone_optional_check
  CHECK (phone IS NULL OR char_length(phone) BETWEEN 8 AND 30);
REVOKE EXECUTE ON FUNCTION public.claim_candidate_pre_registration() FROM authenticated, anon;