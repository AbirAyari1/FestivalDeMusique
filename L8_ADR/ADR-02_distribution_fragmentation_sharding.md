# ADR-02 · Répartir les données par scène : fragmentation Oracle et sharding MongoDB par zones `{SITE, ID_PERSONNE}`

**Statut :** accepté le 11/12/2026 (`L6_Distribution/scripts/02_fragmentation_oracle.sql` à `05_sharding_mongodb.js`).

## 1. Contexte

Le festival compte un siège (0 concert, 0 spectateur rattaché en `Q1`/`Q2`) et trois sites (`SCENE.role = 'Site'`) : **Scène Nord** (`id_scene = 2`), **Scène Sud** (`id_scene = 3`) et **Scène Est** (`id_scene = 4`). Les accès se partagent entre consultations locales par scène et pilotage global au siège (`C5`, `C6`, `Q5`, `Q8`).

Répartition mesurée sur nos données (`L2` et `L6`) :

| Site | Concerts | Billets (`BILLET`) | Spectateurs (`C1`) | CA confirmé (`C5`) | Part spectateurs |
|---|---:|---:|---:|---:|---:|
| Scène Nord (`id_scene = 2`) | 375 (46,0 %) | 173 355 (45,1 %) | 9 993 | 23 134 543,00 € | 45,7 % |
| Scène Sud (`id_scene = 3`) | 250 (30,6 %) | 117 215 (30,5 %) | 7 023 | 15 765 930,00 € | 32,1 % |
| Scène Est (`id_scene = 4`) | 191 (23,4 %) | 93 972 (24,4 %) | 4 856 | 12 376 730,00 € | 22,2 % |
| **Total** | **816** | **384 542** | **21 872** | **51 277 203,00 €** | **100,0 %** |

Sur `L3_Normalisation/operations_a_plat.zip`, **93,75 % des opérations valides sont locales** (`360 536 / 384 589` : la scène du concert est celle du spectateur), contre **6,25 % (24 053) inter-sites**. En cumul sur la saison, **13 016 spectateurs (`C6`, 59,5 %)** ont acheté sur au moins deux sites et **3 766 (`Q5`)** sur les trois sites.

**Contrainte imposée (à confirmer pour le groupe 04) :** localiser les données de chaque site dans son schéma Oracle et son shard MongoDB afin de limiter l'impact d'une panne à un site et de ne pas disperser les spectateurs hors de leur site d'origine.

## 2. Options envisagées

- **A. Oracle centralisé unique avec VPD seulement (L5)** : un seul schéma `FESTIVAL` filtré logiquement par `F_VPD_SITE` et `ROLE_SITE`, sans fragmentation physique ni sharding MongoDB.
- **B. Fragmentation horizontale Oracle par scène + sharding MongoDB par zones `{SITE: 1, ID_PERSONNE: 1}` (L6)** : un schéma par site (`NORD_USER`, `SUD_USER`, `EST_USER` : `CONCERT`, `SPECTATEUR`, et `BILLET` par `CONCERT.id_scene`), vues globales `UNION ALL` sous `CENTRAL_USER` via 4 Database Links (`nord_link`, `sud_link`, `est_link`, `donnees_link`), copie de secours `DONNEES_USER.CONCERT_NORD_REPLIQUE`, et zones MongoDB (`NordZone → shard1-rs`, `SudZone → shard2-rs`, `EstZone → shard3-rs`).
- **C. Sharding MongoDB haché `{ID_PERSONNE: "hashed"}` ou cloud managé multi-AZ (AWS RDS / MongoDB Atlas)** : répartition quasi égale (~33 % par shard, ≈ 7 291 documents chacun) sans zones géographiques.
- **D. Fragmentation des billets selon `SPECTATEUR.id_scene`** au lieu de `CONCERT.id_scene` : chaque billet reste sur le site de rattachement du spectateur.

## 3. Critères

| Critère | A · Oracle central + VPD | B · Fragments par site + MongoDB zones | C · Clé hachée / Cloud managé | D · Billet par site spectateur |
|---|---|---|---|---|
| Cohérence (CAP / PACELC) | ++ (ACID local) | + (vues globales CP : erreur si site coupé ; réplique secours AP statique) | + (replica set `majority`, échanges réseau) | − (jauge d'un concert répartie sur 3 sites pour 24 053 billets) |
| Disponibilité | −− (siège = point unique de panne) | + (panne Nord limitée à Nord + bascule mesurée sur 375 concerts) | ++ (replica sets 3 nœuds / multi-AZ) | + (panne limitée à un site) |
| Latence (requêtes par site) | − (tout remonte au siège) | ++ (93,75 % ops locales ; filtre `SITE` ciblé sur 1 shard) | − (filtre par site en *scatter-gather* sur 3 shards) | − (ventes d'un concert lues sur 3 fragments) |
| Volumétrie, équilibre | + (384 542 billets sur 1 nœud) | − (asymétrie réelle : Nord 45,7 %, Est 22,2 %) | ++ (≈ 33,3 % par shard ; coût mensuel si cloud) | − (même asymétrie Nord 45,7 %) |
| Coût d'exploitation | ++ (1 schéma, 0 lien) | − (4 schémas, 4 liens, 3 shards + `mongos`) | − (cluster shardé ou dépendance fournisseur cloud) | − (identique à B + jointures inter-sites) |
| Sécurité, localisation | + (cloisonnement logique VPD uniquement) | ++ (isolation physique par site ; minimisation CSV vérifiée) | −− (données d'un site dispersées entre shards) | + (spectateurs locaux, billets dispersés) |

## 4. Mesures

- **Fragmentation et vues globales Oracle (`L6_Distribution/preuves/logs/02_fragmentation_oracle.txt`, `03_liens_vues_oracle.txt`, captures 17–24)** : somme des fragments `NORD_USER`, `SUD_USER`, `EST_USER` = **816 concerts** (`375 + 250 + 191`), **384 542 billets** (`173 355 + 117 215 + 93 972`) et **21 872 spectateurs** (`9 993 + 7 023 + 4 856`), sans perte ni doublon ; `V_CONCERTS`, `V_BILLETS` et `V_SPECTATEURS` relisent exactement les mêmes totaux.
- **Panne et reprise (`04_panne_reprise_oracle.txt`, `04_panne_reprise_oracle.sql`, captures 25–27.2)** : `ALTER USER nord_user ACCOUNT LOCK` provoque **`ORA-28000`** ; `CONSULTER_CONCERTS_NORD` bascule sur `donnees_user.concert_nord_replique@donnees_link` et relit **375 concerts**, puis revient sur `nord_link` après `ACCOUNT UNLOCK`.
- **Sharding MongoDB (`05_sharding_mongodb.txt`, `05_sharding_mongodb.js`, captures 9–16 et 28)** : **21 872 documents** importés (0 rejet) depuis `spectateurs_festival.csv` ; répartition physique mesurée : `shard1-rs` = **9 993**, `shard2-rs` = **7 023**, `shard3-rs` = **4 856**, **0 document orphelin** et **2 migrations réussies**.
- **Localité (`operations_a_plat.zip`)** : **93,75 %** des opérations valides ont lieu sur la scène du spectateur, contre **6,25 %** inter-sites, ce qui écarte l'option D.

## 5. Décision

Nous choisissons **B (fragmentation horizontale Oracle par scène et sharding MongoDB par zones `{SITE: 1, ID_PERSONNE: 1}`)** parce que 93,75 % des opérations restent locales, que le placement par site est vérifié avec 0 document orphelin et qu'une panne reste cantonnée à un site (bascule `ORA-28000` testée).

## 6. Conséquences et risques

- **Facile** : cibler un seul schéma Oracle ou un seul shard MongoDB dès que la requête filtre sur le site ; renforcer physiquement le cloisonnement VPD de L5 ; garantir le placement géographique lors des migrations de chunks.
- **Difficile** : les requêtes transverses au siège (`V_BILLETS`, `C6`, `Q5`) sollicitent les trois DB Links en `UNION ALL` (comportement **CP** : une panne de lien fait échouer la vue globale). Une requête MongoDB sans `SITE` balaie les trois shards.
- **Risque : surcharge de la Scène Nord (45,7 % des spectateurs, 45,1 % des billets).** *Parade* : ajouter un second shard dans `NordZone` et découper sur `ID_PERSONNE`, sans changer la clé `{SITE, ID_PERSONNE}`.
- **Risque : copies CTAS statiques et replica set à 1 nœud dans le kit TP** (`L6_Justification_Sharding_CAP_PACELC.docx`). *Parade* : remplacer en production les copies CTAS par une réplication continue (Data Guard / GoldenGate ou vues matérialisées `REFRESH FAST`) et passer chaque shard MongoDB à **3 nœuds (PSS)** avec `writeConcern: "majority"`.
- **Risque : panne d'un site complet.** Les concerts restent lisibles sur la réplique (compromis **AP**, fraîcheur retardée), mais les ventes locales du site s'interrompent ; accepté.
- **Seuils de révision** : si un shard dépasse **60 %** des documents (45,7 % aujourd'hui), nous ajouterons un shard dans sa zone (ou reprendrons **C** si la contrainte de localisation disparaît) ; si les opérations inter-sites dépassent **30 %** (6,25 % aujourd'hui), nous reviendrons à **A** (Oracle central + VPD).

## 7. Volet RGPD

- **Données personnelles concernées** : dans les fragments Oracle `SPECTATEUR`, figurent `email`, `telephone`, `date_inscription` et `id_scene` ; `nom` et `prenom` restent dans `FESTIVAL.PERSONNE` au siège. Dans MongoDB (`festival.spectateurs`), l'en-tête de `L6_Distribution/spectateurs_festival.csv` confirme la minimisation : seuls `ID_PERSONNE`, `DATE_INSCRIPTION`, `ID_SCENE` et `SITE` sont stockés (aucun nom, e-mail ni téléphone).
- **Minimisation (qui voit quoi)** : `NORD_USER`, `SUD_USER` et `EST_USER` n'accèdent qu'aux lignes de leur scène ; `CENTRAL_USER` interroge les vues globales ; les analystes restent sur `V_BILLETS_CONSULT` (L5). Lors des extractions administratives depuis `FESTIVAL.SPECTATEUR`, les privilèges de lecture en clair (interaction avec Data Redaction de L5) restent réservés au compte technique de réplication.
- **Durée de conservation** : profils spectateurs conservés **3 ans** après le dernier billet (base légale : contrat / gestion client, à confirmer avec le DPO), purgés trimestriellement depuis `FESTIVAL` vers les fragments Oracle et MongoDB.
- **Droit à l'effacement** : les fragments étant des copies CTAS sans propagation automatique, l'effacement suit une procédure en quatre étapes : (1) anonymisation/suppression dans `FESTIVAL.PERSONNE` et `FESTIVAL.SPECTATEUR`, (2) `DELETE` par `id_personne` dans le fragment du site concerné, (3) `db.spectateurs.deleteOne({SITE, ID_PERSONNE})` dans MongoDB (routé sur un seul shard, `writeConcern: "majority"`, propagé aux secondaires), (4) suppression des exports CSV temporaires (`spectateurs_festival.csv`) et purge des sauvegardes chiffrées (RMAN / snapshots MongoDB) sous **30 jours**.
- **Localisation et transferts** : chaque schéma de site et chaque zone MongoDB (`NordZone`, `SudZone`, `EstZone`) sont hébergés dans l'Union européenne, sans transfert hors UE. En production, les Database Links et liaisons `mongos ↔ shards` utilisent TLS (TCPS / `requireTLS`), le stockage est chiffré au repos (TDE / disque), et les mots de passe en clair des scripts TP (`03_liens_vues_oracle.sql`) sont remplacés par un Oracle Wallet.

## 8. Liens

`L6_Distribution/scripts/01_mesures_oracle.sql`–`06_verification_finale.sql`, `L6_Distribution/preuves/logs/02_fragmentation_oracle.txt`–`05_sharding_mongodb.txt`, `L6_Distribution/L6_Justification_Sharding_CAP_PACELC.docx`, `L6_Distribution/spectateurs_festival.csv`, `L2_Chargement/M1.2_03_Controle.sql` (`C1`, `C5`, `C6`, `Q1`, `Q2`, `Q5`), `ADR-01`, `ADR-03`.
