# Inventaire des Edge Functions — PRODUCTION

- Projet Supabase : `gsjuduwnqnrpaxrekiwc`
- Branche de documentation : `sec-remediation-20261227-prod`
- Instantané : 27 décembre 2026
- Fonctions actives : 44
- `verify_jwt = false` : 44
- `verify_jwt = true` : 0
- Sources déjà conformes : 11
- Sources restaurées depuis le déploiement : 29
- Divergences source / déploiement conservées en snapshot séparé : 4

| Fonction | Version | verify_jwt | Suivi source | SHA-256 déployé |
|---|---:|:---:|---|---|
| `activate-candidate-account` | 3 | false | Source restaurée | `acb77d2c9cfad1d354ad07ca9fea2a851f8ccb9ea79a166d81857425f8dd7763` |
| `admin-dashboard-metrics` | 4 | false | Source restaurée | `29a8d15b79bcd1622cb6314f1b4941ee56581bcf579a49ce26586e6312855531` |
| `admin-grant-premium-access` | 2 | false | Source restaurée | `46f8e9e3bf8175dcf760ba377f53219e0c7f8f8314c38139677b06ed1c036a56` |
| `admin-list-announcements` | 2 | false | Source restaurée | `0ee00e10aff02a625bb4b469769fdd09ba50753b49ff3a0e199dce6ba43af2f9` |
| `admin-list-courses` | 2 | false | Source restaurée | `968406a6c5ddb72dac4a04e770f8d04214ee874e30ab93a9712f16b0b890e50c` |
| `admin-list-daily-exercises` | 2 | false | Source restaurée | `e548902834bc373a0f81a04915845370c1751cf2b1e2d090eab22c98dda91da0` |
| `admin-list-diagnostic-requests` | 2 | false | Source restaurée | `8f5ab2f9c6a2ad6aabe6fdec8f45866cd5e6baa24621b59569cd4228d18b6616` |
| `admin-list-homework` | 2 | false | Source restaurée | `34796a2b5ebe090412dd18b38d857883800169a8996618a61b09839647269304` |
| `admin-list-inscriptions` | 4 | false | DIVERGENCE — snapshot séparé | `7e48de8cd393594aaf16ae2f170a5c913ae720a9c1e7097e03b257a515bc28f8` |
| `admin-list-payment-adjustments` | 2 | false | Source restaurée | `d2796899ca530caa63cda66d933302f4d40e3d023c581c9e657ea1a0ab7458e3` |
| `admin-list-payments` | 2 | false | Source restaurée | `1bbe5de79f010d5cf2040ba094858950df3e7cca83f4367a70c83678e836857d` |
| `admin-list-premium-options` | 2 | false | Source restaurée | `24d7098eef7f80f6f511861c3e4ff790a11d006d857308face863abffab85e50` |
| `admin-list-service-requests` | 4 | false | Correspondance vérifiée | `ed4a02cdcc25f57aaca431b76c4ca8e237569f9640441ed26aeb412951a61e6f` |
| `admin-list-support-tickets` | 2 | false | Source restaurée | `57b39de7a61105da7d72363819ef7c53301201a88f459a40495031997af406c5` |
| `admin-list-urgent-engine` | 2 | false | Source restaurée | `299ad3dcad2a75b6dcdf317c494e1c3e2f41f725d58c6f2c202d557e7fe40f5b` |
| `admin-list-videos` | 2 | false | Source restaurée | `b1b354bc5e5b8db1230a523e776cad4cd7c7e01dde81dd92c9d49caf748532cf` |
| `admin-return-homework` | 2 | false | Source restaurée | `0917314a91c74f3cce6ea2481e1da389defb4dcfe3cc92faff98f6262de7723d` |
| `admin-review-urgent-engine-reservation` | 2 | false | Source restaurée | `aad2d86f45bf5f2271e494468507c8ac39a0444f08b12999238104f379e139f3` |
| `admin-update-diagnostic-request` | 2 | false | Source restaurée | `d9fd01192298474862da179c977ef3a357633744498c1acbf6f3ff27a4b8be25` |
| `admin-update-inscription` | 2 | false | Source restaurée | `3830bcb3a1df4f30bbbeafea0ecba9a8a3be0194d9320dccbb275d099c1793ba` |
| `admin-update-payment-adjustment` | 2 | false | Source restaurée | `39c1959c968a5d0ddca22a54983a7c37481087d7a22ffd3e1123049af6dacd8c` |
| `admin-update-service-request` | 4 | false | Correspondance vérifiée | `e8642811176014192fb3c7a85be14cdd4d518c9bcaac07f99ae3db1779aa270a` |
| `admin-update-support-ticket` | 2 | false | Source restaurée | `52cc3037a63cd797d16b88fa4230db6559863d51a0e9209fccfedc1d24b4e504` |
| `admin-upsert-announcement` | 2 | false | Source restaurée | `3115f8f86df322f763a3bff042c9583d16fb74256059326369592cb5159a9479` |
| `admin-upsert-course` | 2 | false | Source restaurée | `db393e33bd05e10f86eb968525a09f4914e55a5fb68b02c4c87dc1c730ea0865` |
| `admin-upsert-daily-exercise` | 2 | false | Source restaurée | `d3a4ea65b55c43c16f132c6ba55726818564267e414495f0d6d839932fa7f7d1` |
| `admin-upsert-homework` | 2 | false | Source restaurée | `2dc21ab37909603e1d9f1e70fdae515e6416e486a309bedf6f80f3a92b5f4ee4` |
| `admin-upsert-lesson` | 2 | false | Source restaurée | `c6fb2212cec7050964a34f41865a23162f994d9d245797af4d1413cd776c33c7` |
| `admin-upsert-urgent-engine-campaign` | 2 | false | Source restaurée | `6f9bf0f223e2e255d26106644aafdc331e3dd9498e66e26904219c85b69d296c` |
| `admin-upsert-video` | 2 | false | Source restaurée | `4c43661685a5ede95a82434b2829d406f5380e4cbfad24008616c86551c8cd76` |
| `admin-verify-payment` | 3 | false | Correspondance vérifiée | `8d8012e8bd2686ab792ecdd468f0c8366e5dc3b0c5493dde67206069259a6215` |
| `candidate-list-service-requests` | 3 | false | Correspondance vérifiée | `81eba31f02df2eb6898ea2ada076a399aa7476e849d77e83a04c0c867b9d008d` |
| `candidate-portal-api` | 4 | false | Source restaurée | `262ff94cb80c1ef7f268ddb1304c8e0f0f3e1aab95e9ea6c336094e7a11709c3` |
| `daily-exercise-correction` | 3 | false | Correspondance vérifiée | `26a39543769aa8909c890613a85af2764a3b841da1444ed16565478fd4c7e0c3` |
| `daily-exercise-list` | 3 | false | Correspondance vérifiée | `c6aee1cc642afbdf4645ea506472eca3978e85155a88707c476623f20fc50aa4` |
| `daily-exercise-quota` | 3 | false | Correspondance vérifiée | `8e9d23336e00c7d9b103d99fa0cdab6852d217f19860a65ca0d859d83f269d63` |
| `daily-exercise-submit` | 3 | false | Correspondance vérifiée | `38dd47c330e5ceb129ea19d60b00f8b2b332c339ddb459d4d06ce5e06fec92ea` |
| `daily-exercise-visitor` | 2 | false | Correspondance vérifiée | `54160ff8f3249bc898a4755d912104dfd9bac86fd0c0544c250c36671e19e2b2` |
| `dispatch-email-notifications` | 6 | false | DIVERGENCE — snapshot séparé | `3efe86f08a31326aad7daa7744b81a74a59592532e5bbbe289ae93702c9bff9e` |
| `public-list-announcements` | 3 | false | Correspondance vérifiée | `d2a3f8066fb8e74938d3dcffb6724308012098e605661d8a6ceb06f8f5030afd` |
| `request-candidate-otp` | 3 | false | Source restaurée | `138260cdbdf660f8bee34266e5608aff372c52fed84094a749bb6855d3fe77dc` |
| `submit-diagnostic` | 2 | false | Correspondance vérifiée | `ada1ff2a89a85f18035635ff2926de64acca4709d68f6b7da0320030f4923b94` |
| `submit-manual-payment` | 4 | false | DIVERGENCE — snapshot séparé | `0e27f76777d36c8fe64e70ac2fc4da449eacab32807b9579426e1eef3307fdc1` |
| `submit-service-request` | 9 | false | DIVERGENCE — snapshot séparé | `b27befdc856f2d3d46de92b411fb03a732684a5984720a2260f190c8ccda7181` |

Les snapshots sous `supabase/deployed-snapshots/` ne sont pas des sources de déploiement. Pour les quatre divergences, la source existante dans `supabase/functions/` a été conservée sans écrasement. Les écarts doivent être examinés avant tout déploiement.

`verify_jwt=false` ne signifie pas automatiquement qu'une fonction est publique. Chaque fonction doit faire l'objet d'une revue de l'authentification interne, des rôles, des secrets, des données accessibles et des limites d'abus.