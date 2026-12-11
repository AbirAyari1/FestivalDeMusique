# L8 · ADR — Festival de Musique (Groupe 04)

Ce dossier rassemble les fiches de décision d'architecture (ADR) du projet, rédigées au format demandé (`Projet_ADR_modele_et_consignes.docx`) et appuyées sur les données et mesures des livrables L1 à L7.

## Contenu

| Fichier | Domaine | Décision documentée | Livrables liés |
|---|---|---|---|
| [`ADR-01_forfait_multi_scenes_tout_ou_rien.md`](./ADR-01_forfait_multi_scenes_tout_ou_rien.md) | Relationnel | Forfait multi-scènes « tout ou rien » et contrôle de jauge via `PKG_FORFAIT` (`SELECT ... FOR UPDATE`) | L1, L2, L4, L5 |
| [`ADR-02_distribution_fragmentation_sharding.md`](./ADR-02_distribution_fragmentation_sharding.md) | Distribution | Fragmentation horizontale Oracle par scène et sharding MongoDB par zones `{SITE: 1, ID_PERSONNE: 1}` | L5, L6 |
| [`ADR-03_architecture_nosql_catalogue_pic.md`](./ADR-03_architecture_nosql_catalogue_pic.md) | NoSQL | Catalogue concerts dans MongoDB et accès mémoire dans Redis (`HASH`, `SET`, `ZSET`) au pic de mise en vente | L2, L5, L7 |
| [`scripts/verifier_mesures_adr.py`](./scripts/verifier_mesures_adr.py) | Contrôle | Recalcul et vérification croisée des chiffres cités dans les trois ADR à partir des CSV et journaux du dépôt | L3, L6, L7, L8 |

Trois ADR sont fournis (un par domaine conseillé : relationnel, distribution, NoSQL) afin de couvrir l'ensemble de la grille de notation (`ADR-01` à `ADR-03`).

## Point ouvert : contrainte imposée du Groupe 04

La contrainte spécifique attribuée au Groupe 04 n'apparaît ni dans le dépôt ni dans les documents de sujet. Les trois fiches retiennent donc une hypothèse cohérente avec ce qui a été mis en œuvre en L4–L7 (isolation/localisation des spectateurs par site et absence de sur-réservation au pic de mise en vente), signalée par `(à confirmer pour le groupe 04)`. Si l'enseignante a fixé une autre contrainte, elle devra être reportée dans la rubrique 1 de chaque ADR (avec une note de révision si elle modifie une décision).

## Vérification des chiffres

```bash
python L8_ADR/scripts/verifier_mesures_adr.py
```

Le script relit `L3_Normalisation/operations_a_plat.zip`, `L6_Distribution/spectateurs_festival.csv`, `L7_NoSQL/concerts.csv` et `L6_Distribution/preuves/logs/*.txt`, puis vérifie que les valeurs citées dans les trois ADR correspondent exactement aux données du dépôt.
