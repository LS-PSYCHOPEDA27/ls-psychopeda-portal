
CREATE OR REPLACE FUNCTION public.protect_payment_finance_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NOT (SELECT private.is_admin()) THEN
    IF NOT (SELECT private.is_finance_agent()) THEN
      RAISE EXCEPTION 'Action réservée à l’équipe financière.';
    END IF;

    IF NEW.user_id IS DISTINCT FROM OLD.user_id
      OR NEW.amount IS DISTINCT FROM OLD.amount
      OR NEW.method IS DISTINCT FROM OLD.method
      OR NEW.reference IS DISTINCT FROM OLD.reference
      OR NEW.payment_type IS DISTINCT FROM OLD.payment_type
      OR NEW.proof_path IS DISTINCT FROM OLD.proof_path
      OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at
      OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
      RAISE EXCEPTION 'L’agent financier ne peut pas modifier les données initiales du paiement.';
    END IF;

    IF NEW.status NOT IN ('confirmed','rejected')
      OR NEW.verified_by IS DISTINCT FROM (SELECT auth.uid())
      OR NEW.verified_at IS NULL THEN
      RAISE EXCEPTION 'Une vérification financière complète est obligatoire.';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.protect_profile_privileged_fields()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NOT (SELECT private.is_admin()) THEN
    IF NEW.role IS DISTINCT FROM OLD.role THEN
      RAISE EXCEPTION 'Modification du rôle interdite.';
    END IF;
    IF NEW.candidate_code IS DISTINCT FROM OLD.candidate_code THEN
      RAISE EXCEPTION 'Modification de l’identifiant candidat interdite.';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.set_payment_verification()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.status IS DISTINCT FROM OLD.status THEN
    IF NOT (SELECT private.is_admin()) THEN
      RAISE EXCEPTION 'Action réservée à l’administrateur.';
    END IF;

    IF NEW.status IN ('confirmed','rejected') THEN
      NEW.verified_by := (SELECT auth.uid());
      NEW.verified_at := now();
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;
