# L8 - ADR

On a écrit trois ADR, un par grand choix d'architecture du projet. Ils suivent le modèle donné avec le sujet (`Projet_ADR_modele_et_consignes`).

| Fichier | Sujet | Ce qu'on a décidé | Livrables concernés |
|---|---|---|---|
| `ADR-01_forfait_multi_scenes_tout_ou_rien.md` | Relationnel | Le forfait multi-scènes passe par le package `PKG_FORFAIT`, avec un `SELECT ... FOR UPDATE` sur chaque concert | L1, L2, L4, L5 |
| `ADR-02_distribution_fragmentation_sharding.md` | Distribution | Fragmentation Oracle par scène et sharding MongoDB par zones `{SITE: 1, ID_PERSONNE: 1}` | L5, L6 |
| `ADR-03_architecture_nosql_catalogue_pic.md` | NoSQL | Catalogue des concerts dans MongoDB, lectures rapides dans Redis pendant le pic de mise en vente | L2, L5, L7 |

Le sujet en demande deux. Dans le rapport, l'ADR-01 et l'ADR-02 sont dans le corps, en version un peu raccourcie pour tenir dans les 12 pages, et l'ADR-03 est en annexe. Les fichiers de ce dossier sont les versions complètes.

## Contrainte imposée

On n'a pas reçu de contrainte particulière pour le groupe 04. Chaque ADR dit donc quelle contrainte on s'est fixée nous-mêmes, en lien avec ce qu'on a construit en L4 à L7 : pas de sur-réservation au pic, données des spectateurs gardées sur leur site, aucune donnée personnelle de spectateur dans le catalogue NoSQL.

## Vérifier les chiffres

```bash
python L8_ADR/scripts/verifier_mesures_adr.py
```

Le script relit `L3_Normalisation/operations_a_plat.zip`, `L6_Distribution/spectateurs_festival.csv`, `L7_NoSQL/concerts.csv` et les logs de `L6_Distribution/preuves/logs/`, recalcule les chiffres cités dans les trois ADR et vérifie qu'ils correspondent.
