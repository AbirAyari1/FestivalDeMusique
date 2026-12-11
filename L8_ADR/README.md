# L8 · Architecture Decision Records (ADR) — Festival de Musique (Groupe 04)

Ce livrable formalise les décisions d'architecture majeures de la plateforme de données du **Festival de Musique sur trois scènes** (Scène Nord, Scène Sud, Scène Est et Siège), conformément aux consignes de `Projet_Plateforme_de_donnees_sujet.docx` et au modèle imposé par `Projet_ADR_modele_et_consignes.docx`.

---

## 1. Plan structuré et spécifié de L8

### 1.1 Choix du périmètre : 3 ADR couvrant les trois domaines du projet
Les documents de consignes demandent au minimum deux ADR et recommandent de couvrir les trois domaines architecturaux du cours (**Relationnel**, **Distribution**, **NoSQL**), la grille de notation attribuant la note maximale (`2/2`) lorsque *« les trois ADR remplissent les six points »* (numérotés `ADR-01` à `ADR-03`).

Nous livrons donc **3 ADR complémentaires**, directement adossés aux scripts, données et mesures des livrables `L1` à `L7` :

| ID | Fichier | Domaine | Décision structurante | Livrables liés |
|---|---|---|---|---|
| **ADR-01** | [`ADR-01_forfait_multi_scenes_tout_ou_rien.md`](./ADR-01_forfait_multi_scenes_tout_ou_rien.md) | Relationnel | Garantir le forfait multi-scènes « tout ou rien » et le respect des jauges via le package PL/SQL Oracle `PKG_FORFAIT` avec verrouillage ordonné (`SELECT ... FOR UPDATE`) | L1, L2, L4, L5 |
| **ADR-02** | [`ADR-02_distribution_fragmentation_sharding.md`](./ADR-02_distribution_fragmentation_sharding.md) | Distribution | Répartir les données par scène : fragmentation horizontale Oracle (`NORD_USER`, `SUD_USER`, `EST_USER`, vues `UNION ALL` sous `CENTRAL_USER`) et sharding MongoDB par zones `{SITE: 1, ID_PERSONNE: 1}` | L5, L6 |
| **ADR-03** | [`ADR-03_architecture_nosql_catalogue_pic.md`](./ADR-03_architecture_nosql_catalogue_pic.md) | NoSQL | Combiner MongoDB (catalogue documentaire indexé `festival_l7.concerts`) et Redis (`HASH`/`SET`/`ZSET` en mémoire) pour absorber les consultations catalogue au pic de mise en vente | L2, L5, L7 |

### 1.2 Contrainte imposée du Groupe 04 (point n°2 de la grille)

> **À valider par l'équipe / l'enseignante avant remise finale :** la contrainte spécifique attribuée au Groupe 04 n'était pas renseignée dans le dépôt ni dans les deux fichiers de consignes. Les 3 ADR intègrent donc une **hypothèse de contrainte explicite et cohérente avec les choix déjà implémentés en L5, L6 et L7** :
> 1. **Localisation et minimisation par site (RGPD)** : les données personnelles des spectateurs restent rattachées à leur site d'origine (`NORD`, `SUD`, `EST`) sans exposition de coordonnées en clair hors du périmètre autorisé (VPD + Data Redaction en L5, fragmentation par scène + zones MongoDB en L6).
> 2. **Intégrité transactionnelle au pic de mise en vente** : zéro sur-réservation et atomicité stricte sur les forfaits multi-scènes malgré le pic du 18/03/2026 (`C4 = 15 661` opérations/jour).
>
> Si l'enseignante a communiqué une contrainte différente (ex. RTO/RPO chiffré, budget cloud plafonné ou interdiction de réplication hors site), seules les mentions balisées `[Contrainte imposée — à confirmer]` dans chaque ADR devront être ajustées **sans réécrire l'historique** (ajout d'une note de révision conformément au modèle).

### 1.3 Structure imposée respectée dans chaque ADR
Chaque fiche respecte strictement les **8 rubriques du modèle** (`Projet_ADR_modele_et_consignes.docx`) :
1. **Contexte** (besoin métier, requêtes/opérations, volumes réels, valeurs de contrôle C1–C9 et contrainte imposée).
2. **Options envisagées** (4 options sérieuses et défendables par ADR, incluant au moins un service cloud managé ou un moteur alternatif crédible).
3. **Critères** (tableau comparatif `−−` à `++` avec fait mesuré entre parenthèses sur les 6 axes : cohérence, disponibilité, latence, volumétrie/équilibre, coût, sécurité & chiffrement au repos/transit).
4. **Mesures** (commandes/scripts exacts, résultats vérifiés dans le dépôt, renvois aux logs, captures et annexes).
5. **Décision** (formulation directe « Nous choisissons … parce que … »).
6. **Conséquences et risques** (ce qui devient facile, ce qui devient difficile, risques + parades concrètes, et **seuils chiffrés de révision**).
7. **Volet RGPD** (5 rubriques complètes : données personnelles, minimisation « qui voit quoi », durée de conservation & mécanisme de purge/TTL, effacement de bout en bout copies/répliques/caches/sauvegardes compris, localisation & chiffrement).
8. **Liens** (scripts, logs, captures, valeurs de contrôle et autres ADR).

---

## 2. Vérification reproductible des mesures citées

Le script [`scripts/verifier_mesures_adr.py`](./scripts/verifier_mesures_adr.py) vérifie automatiquement, depuis les fichiers du dépôt (`L3_Normalisation/operations_a_plat.zip`, `L6_Distribution/spectateurs_festival.csv`, `L7_NoSQL/concerts.csv`, et les journaux `L6_Distribution/preuves/logs/*.txt`), toutes les métriques quantitatives citées dans les trois ADR.

```bash
python L8_ADR/scripts/verifier_mesures_adr.py
```

---

## 3. Matrice de conformité à la grille de notation ADR (6 points)

| N° | Critère vérifié | ADR-01 (Relationnel) | ADR-02 (Distribution) | ADR-03 (NoSQL) |
|---|---|---|---|---|
| 1 | Chiffres du projet dans le contexte | C3, C4, C5, C7, C8, Q4, Q10, pics horaire/minute | C1, C5, C6, Q1, Q2, Q5, 93,75 % local / 6,25 % inter-sites | 816 concerts, 3 scènes, 5 catégories, C4 (20×), 1 448 167 places |
| 2 | Contrainte imposée explicite | Intégrée (rubriques 1, 2, 3, 5, 6, 7 — à confirmer) | Intégrée (rubriques 1, 2, 3, 5, 6, 7 — à confirmer) | Intégrée (rubriques 1, 2, 3, 5, 6, 7 — à confirmer) |
| 3 | ≥ 3 options sérieuses | 4 options (PL/SQL, 2PC, MongoDB Atlas/shardé, Redis Lua) | 4 options (Oracle VPD seul, Oracle+Mongo zones, Hash/Cloud, par spectateur) | 4 options (Oracle seul, MongoDB+Redis, Elasticsearch, Cassandra/DynamoDB) |
| 4 | Critères appuyés sur des mesures | Concurrence 12/10 → `ORA-20002`, 11 tests L4, L5 (396→4 blocs), L6 `ORA-28000` | Logs L6 02–05, 0 orphelin, 2 migrations, `ORA-28000` + bascule 375 concerts | Scripts L7 + captures 1–8 (816 docs/HASH, 191 scène 4, 145 jazz, top 5) |
| 5 | Inconvénient + seuil de révision | SPOF/contention ; seuil > 100 achats/s ou p95 > 500 ms | Déséquilibre Nord 45,7 %, CTAS statique ; seuils > 60 % / > 30 % inter-sites | Tri-stockage + N+1 Redis ; seuils < 10k concerts & < 500 req/s ou besoin full-text |
| 6 | Volet RGPD complet (5 rubriques) | PII, VPD/Redaction/Audit, durées 1/3/10 ans, purge multi-copies, UE/TLS/TDE | Minimisation CSV vérifiée, VPD/schémas, 3 ans, effacement cascade+shard, UE/TCPS | Zéro PII spectateur, ACL Redis, Date BSON/TTL, purge cache+AOF/RDB, UE/TLS |
