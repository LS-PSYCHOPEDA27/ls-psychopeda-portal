
create table if not exists public.homologation_test_runs (
  id uuid primary key default gen_random_uuid(),
  product text not null,
  version text not null,
  environment text not null,
  artifact_sha256 text not null,
  passed_count integer not null check (passed_count >= 0),
  failed_count integer not null check (failed_count >= 0),
  executed_at timestamptz not null default now(),
  evidence_note text not null
);

create table if not exists public.homologation_test_results (
  id uuid primary key default gen_random_uuid(),
  run_id uuid not null references public.homologation_test_runs(id) on delete cascade,
  test_code text not null,
  test_name text not null,
  result text not null check (result in ('passed','failed','not_run')),
  evidence text not null,
  unique (run_id, test_code)
);

alter table public.homologation_test_runs enable row level security;
alter table public.homologation_test_results enable row level security;
revoke all on table public.homologation_test_runs from anon, authenticated;
revoke all on table public.homologation_test_results from anon, authenticated;

with new_run as (
  insert into public.homologation_test_runs
    (product, version, environment, artifact_sha256, passed_count, failed_count, evidence_note)
  values
    ('LS-PSYCHOPEDA vitrine', 'V3.2.2', 'Banc local isolé - base SQLite temporaire',
     '3b50cdd03f6937ce1085bb9b723c241e7da019ef007810748d5d146321960b7e',
     14, 0,
     'Exécution réelle de test_api.py le 2026-12-05. Sortie console : 14 contrôles PASS. Serveur et base temporaires nettoyés à la fin. Aucun test de navigateur, Supabase runtime, Netlify ou production inclus.')
  returning id
)
insert into public.homologation_test_results (run_id, test_code, test_name, result, evidence)
select new_run.id, v.test_code, v.test_name, 'passed', v.evidence
from new_run
cross join (values
 ('T01','Mode local isolé confirmé','Sortie test_api.py : PASS Mode local isolé confirmé'),
 ('T02','Base SQLite temporaire distincte','Sortie test_api.py : PASS Base SQLite temporaire distincte de la base livrée'),
 ('T03','Jeton administrateur temporaire généré','Sortie test_api.py : PASS Jeton administrateur temporaire généré'),
 ('T04','Session serveur et cookie HttpOnly','Sortie test_api.py : PASS Session serveur et cookie HttpOnly'),
 ('T05','Compteur atomique sous concurrence','Sortie test_api.py : PASS deux acceptées et quatre refusées sous concurrence'),
 ('T06','Tentative sans cookie refusée','Sortie test_api.py : PASS Tentative sans cookie refusée'),
 ('T07','Inscription valide créée en base temporaire','Sortie test_api.py : PASS Inscription valide créée dans la base temporaire'),
 ('T08','Doublon e-mail refusé','Sortie test_api.py : PASS Doublon e-mail refusé'),
 ('T09','E-mail invalide refusé','Sortie test_api.py : PASS E-mail invalide refusé'),
 ('T10','Montant client ignoré au profit du catalogue serveur','Sortie test_api.py : PASS Montant client ignoré : catalogue serveur prioritaire'),
 ('T11','Montant calculé par le catalogue serveur','Sortie test_api.py : PASS Montant calculé par le catalogue serveur (25 000 F CFA)'),
 ('T12','Publication sans jeton administrateur refusée','Sortie test_api.py : PASS Publication sans jeton admin refusée'),
 ('T13','Publication locale autorisée avec jeton','Sortie test_api.py : PASS Publication locale autorisée avec jeton'),
 ('T14','Annonce publiée visible dans le flux public','Sortie test_api.py : PASS Annonce publiée visible dans le flux public')
) as v(test_code, test_name, evidence);
