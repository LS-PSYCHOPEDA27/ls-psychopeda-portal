BEGIN;

DO $preflight$
DECLARE
  v_count bigint;
  v_has_column boolean;
BEGIN
  IF to_regclass('public.diagnostic_requests') IS NULL THEN
    RAISE EXCEPTION 'Précondition échouée : public.diagnostic_requests est absente.';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public'
      AND table_name='diagnostic_requests'
      AND column_name='user_id'
  ) INTO v_has_column;

  IF v_has_column THEN
    RAISE EXCEPTION 'Arrêt de sécurité : user_id existe déjà. Vérifier son type et sa contrainte avant toute opération.';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.diagnostic_requests;

  IF v_count <> 7 THEN
    RAISE EXCEPTION 'Arrêt de sécurité : 7 demandes historiques attendues, % trouvées. Refaire la revue avant exécution.', v_count;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.diagnostic_requests'::regclass
      AND conname='diagnostic_requests_reference_key'
      AND contype='u'
  ) THEN
    RAISE EXCEPTION 'Arrêt de sécurité : contrainte UNIQUE(reference) non trouvée.';
  END IF;
END;
$preflight$;

ALTER TABLE public.diagnostic_requests
  ADD COLUMN user_id uuid NULL;

ALTER TABLE public.diagnostic_requests
  ADD CONSTRAINT diagnostic_requests_user_id_fkey
  FOREIGN KEY (user_id)
  REFERENCES auth.users(id)
  ON DELETE RESTRICT;

CREATE INDEX diagnostic_requests_user_id_idx
  ON public.diagnostic_requests(user_id);

COMMENT ON COLUMN public.diagnostic_requests.user_id IS
  'Compte Auth propriétaire de la demande. Renseigné exclusivement par la passerelle serveur après validation du jeton. Les demandes historiques non rapprochées restent NULL.';

DO $postflight$
DECLARE
  v_count bigint;
  v_linked bigint;
BEGIN
  SELECT count(*), count(*) FILTER (WHERE user_id IS NOT NULL)
    INTO v_count, v_linked
  FROM public.diagnostic_requests;

  IF v_count <> 7 OR v_linked <> 0 THEN
    RAISE EXCEPTION 'Contrôle final échoué : total %, demandes historiques rattachées %; annulation.', v_count, v_linked;
  END IF;
END;
$postflight$;

COMMIT;