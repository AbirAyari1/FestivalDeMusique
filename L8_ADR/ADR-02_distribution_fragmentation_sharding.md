# ADR-02 · Répartir les données par scène : fragmentation horizontale Oracle et sharding MongoDB par zones `{SITE, ID_PERSONNE}`

**Statut :** accepté le 11/12/2026 (implémenté dans `L6_Distribution/scripts/02_fragmentation_oracle.sql` à `05_sharding_mongodb.js` et justifié dans `L6_Justification_Sharding_CAP_PACELC.docx`).

> **[Contrainte imposée — à confirmer pour le Groupe 04]** : en l'absence de contrainte spécifique consignée dans le dépôt, cet ADR retient l'hypothèse directement traduite dans L5 et L6 : **les données propres à chaque scène (`NORD`, `SUD`, `EST`), en particulier les profils des spectateurs rattachés, restent localisées sur leur site d'origine afin de garantir l'autonomie locale, la minimisation et la souveraineté par site**.

---

## 1. Contexte

L'organisation du Festival de Musique repose sur **un siège** (sans concert ni spectateur rattaché, `Q1`/`Q2`) et **trois sites géographiques** (`SCENE` de rôle `'Site'`) : **Scène Nord** (`id_scene = 2`), **Scène Sud** (`id_scene = 3`) et **Scène Est** (`id_scene = 4`). Les deux requêtes structurelles à concilier sont les consultations locales par site (billets, concerts, spectateurs d'une scène) et le pilotage consolidé au siège (chiffre d'affaires `C5`, remplissage `Q8`, spectateurs multi-sites `C6` et `Q5`).

Les volumes mesurés sur nos données (définitions du sujet et fragments L6) montrent une répartition nettement asymétrique mais fortement locale :

| Site | Concerts | Billets chargés (`BILLET`) | Spectateurs (`C1`) | CA confirmé (`C5`) | Part des spectateurs |
|---|---:|---:|---:|---:|---:|
| **Scène Nord** (`id_scene = 2`) | 375 (46,0 %) | 173 355 (45,1 %) | 9 993 | 23 134 543,00 € | **45,7 %** |
| **Scène Sud** (`id_scene = 3`) | 250 (30,6 %) | 117 215 (30,5 %) | 7 023 | 15 765 930,00 € | **32,1 %** |
| **Scène Est** (`id_scene = 4`) | 191 (23,4 %) | 93 972 (24,4 %) | 4 856 | 12 376 730,00 € | **22,2 %** |
| **Total** | **816** | **384 542** | **21 872** | **51 277 203,00 €** | **100,0 %** |

Trois mesures complémentaires cadrent l'architecture distribuée :
- **93,75 % des opérations valides sont locales** (`360 536 / 384 589` dans `L3_Normalisation/operations_a_plat.zip`), c'est-à-dire que la scène du concert coïncide avec la scène de rattachement du spectateur ; seules **6,25 % (24 053 opérations)** sont inter-sites.
- En revanche, sur toute la durée de la programmation, **13 016 spectateurs sur 21 872 (`C6`, 59,5 %)** ont au moins une opération valide sur deux sites ou plus, et **3 766 (`Q5`, 17,2 %)** ont un billet confirmé sur les trois scènes.
- **Contrainte imposée [à confirmer] :** maintenir les données opérationnelles et les spectateurs sur le fragment/shard de leur site d'origine, limiter le rayon d'impact d'une panne à un seul site, et permettre une lecture consolidée depuis le siège (`CENTRAL_USER`).

---

## 2. Options envisagées

- **A. Base Oracle centralisée unique avec cloisonnement logique VPD uniquement (L5)** : toutes les lignes restent dans un seul schéma `FESTIVAL` ; l'isolation par site est assurée par `F_VPD_SITE` et `ROLE_SITE` (`SITE_NORD`, `SITE_SUD`, `SITE_EST`), sans fragmentation physique ni sharding MongoDB.
- **B. Fragmentation horizontale Oracle par scène + sharding MongoDB par zones sur clé composée `{SITE: 1, ID_PERSONNE: 1}` (L6)** :
  - Côté Oracle : un schéma par site (`NORD_USER`, `SUD_USER`, `EST_USER`) portant `CONCERT`, `SPECTATEUR` (par `id_scene`) et `BILLET` (fragmentation dérivée selon `CONCERT.id_scene`), reliés au siège `CENTRAL_USER` via 4 Database Links (`nord_link`, `sud_link`, `est_link`, `donnees_link`), vues globales `UNION ALL` (`V_CONCERTS`, `V_BILLETS`, `V_SPECTATEURS`) et copie de secours `DONNEES_USER.CONCERT_NORD_REPLIQUE`.
  - Côté MongoDB : collection `festival.spectateurs` shardée sur `{SITE: 1, ID_PERSONNE: 1}` avec zones géographiques (`NordZone → shard1-rs`, `SudZone → shard2-rs`, `EstZone → shard3-rs`).
- **C. Sharding MongoDB par clé hachée `{ID_PERSONNE: "hashed"}` (ou service cloud managé multi-AZ : AWS RDS + MongoDB Atlas)** : répartition quasi uniforme (~33 % par shard, ≈ 7 291 spectateurs chacun) sans contrainte de zone géographique, avec haute disponibilité gérée par le fournisseur cloud.
- **D. Fragmentation des billets selon la scène de rattachement du spectateur (`SPECTATEUR.id_scene`)** plutôt que selon la scène du concert (`CONCERT.id_scene`) : les billets d'un spectateur Nord restent sur le schéma Nord même lorsqu'il achète un concert sur la Scène Sud ou Est.

---

## 3. Critères

| Critère | A · Oracle central + VPD seul | B · Fragmentation par site + MongoDB zones | C · Clé hachée / Cloud managé | D · Fragmentation billet par spectateur |
|---|---|---|---|---|
| **Cohérence (CAP / PACELC)** | **++** (ACID local, aucune réplique) | **+** (vues globales CP : erreur si site coupé ; réplique secours AP/statique ; fragments disjoints sans perte) | **+** (CP en replica set `majority`, latence réseau inter-shards) | **−** (jauge d'un concert dispersée sur 3 fragments pour les 24 053 ops inter-sites) |
| **Disponibilité / tolérance pannes** | **−−** (siège = SPOF unique pour les 3 scènes) | **+** (panne Nord isolée à Nord + bascule `CONSULTER_CONCERTS_NORD` mesurée sur 375 concerts) | **++** (replica sets 3 nœuds / Multi-AZ cloud) | **+** (panne limitée à un site) |
| **Latence (requêtes par site)** | **−** (tout remonte au siège ; scan complet sans partitionnement) | **++** (93,75 % ops locales ; requêtes par `SITE` routées sur 1 seul shard) | **−** (requête par site en *scatter-gather* sur les 3 shards) | **−** (contrôle jauge et billetterie concert interrogent 3 sites) |
| **Volumétrie & équilibre** | **+** (384 542 billets tiennent sur 1 nœud) | **−** (déséquilibre réel : Nord = 45,7 % vs Est = 22,2 %) | **++** (≈ 33,3 % par shard ; coût cloud récurrent) | **−** (même asymétrie Nord 45,7 %) |
| **Coût d'exploitation** | **++** (1 schéma, 0 DB Link, 0 cluster) | **−** (4 schémas, 4 DB Links, 3 shards + `mongos` + config servers) | **−** (cluster shardé ou frais mensuels cloud + dépendance fournisseur) | **−** (complexité identique à B + jointures inter-sites plus coûteuses) |
| **Sécurité & localisation RGPD** | **+** (VPD + masquage L5, mais séparation physique absente) | **++** (isolation physique par site + respect strict de la localisation ; minimisation CSV vérifiée) | **−−** (données d'un site dispersées entre shards ; vigilance souveraineté si cloud US) | **+** (PII spectateur locales, mais billets dispersés hors scène du concert) |

---

## 4. Mesures

1. **Complétude et disjonction de la fragmentation Oracle (`L6_Distribution/preuves/logs/02_fragmentation_oracle.txt`, `03_liens_vues_oracle.txt`, captures 17–24, annexe L6)** :
   - Somme des fragments `NORD_USER` + `SUD_USER` + `EST_USER` : `375 + 250 + 191 = 816` concerts, `173 355 + 117 215 + 93 972 = 384 542` billets, `9 993 + 7 023 + 4 856 = 21 872` spectateurs — **exactement égal au schéma source `FESTIVAL`**.
   - Vues globales `CENTRAL_USER` (`V_CONCERTS`, `V_BILLETS`, `V_SPECTATEURS` en `UNION ALL` via `nord_link`, `sud_link`, `est_link`) : `816`, `384 542` et `21 872` lignes relues.
2. **Simulation de panne et reprise (`L6_Distribution/preuves/logs/04_panne_reprise_oracle.txt`, `04_panne_reprise_oracle.sql`, captures 25–27.2, annexe L6)** :
   - État nominal : `EXEC CONSULTER_CONCERTS_NORD` lit **375 concerts** sur `nord_user.concert@nord_link`.
   - Panne simulée (`ALTER USER nord_user ACCOUNT LOCK`) : erreur **`ORA-28000 : account is locked`**, interceptée par la procédure qui bascule automatiquement sur `donnees_user.concert_nord_replique@donnees_link` et relit **375 concerts**.
   - Reprise (`ACCOUNT UNLOCK`) : retour au lien nominal avec **375 concerts** lus.
3. **Placement géographique et intégrité du sharding MongoDB (`L6_Distribution/preuves/logs/05_sharding_mongodb.txt`, `05_sharding_mongodb.js`, captures 9–16 et 28, annexe L6)** :
   - Import de `spectateurs_festival.csv` : **21 872 documents importés, 0 rejet**.
   - Clé `{SITE: 1, ID_PERSONNE: 1}` avec plages `[SITE, MinKey] → [SITE\0, MinKey]` : `shard1-rs` (`NordZone`) possède **9 993 documents (45,7 %)**, `shard2-rs` (`SudZone`) **7 023 (32,1 %)**, `shard3-rs` (`EstZone`) **4 856 (22,2 %)** ; **0 document orphelin** et **2 migrations réussies** dans `sh.status()`.
4. **Taux de localité mesuré sur `L3_Normalisation/operations_a_plat.zip`** : **93,75 % d'opérations locales** (`360 536`) contre **6,25 % inter-sites** (`24 053`), écartant l'option D qui casserait la localité du contrôle de jauge par concert.

---

## 5. Décision

Nous choisissons **l'option B (fragmentation horizontale Oracle par scène avec vues globales et réplique de secours, couplée au sharding MongoDB par zones sur `{SITE: 1, ID_PERSONNE: 1}`)** parce qu'elle respecte la contrainte de localisation par site avec **0 document orphelin**, garde **93,75 %** des opérations en local et isole une panne de site (`ORA-28000` contenu sur Nord avec bascule de secours).

---

## 6. Conséquences et risques

- **Ce qui devient facile** : les requêtes filtrées par scène/site ciblent un seul schéma Oracle ou un seul shard MongoDB sans *scatter-gather* ; les droits d'accès par site sont renforcés physiquement en complément de la VPD (L5) ; le placement géographique reste garanti même lors d'un rééquilibrage MongoDB grâce aux zones.
- **Ce qui devient difficile** : les requêtes transverses au siège (`V_BILLETS`, `C6` = 13 016 spectateurs multi-sites, `Q5` = 3 766 spectateurs sur les 3 sites) traversent les 3 DB Links en `UNION ALL` (compromis **CP** : si un lien tombe, la vue globale échoue au lieu de servir des chiffres partiels). De même, une requête MongoDB sans prédicat `SITE` interroge les 3 shards.
- **Risque 1 : déséquilibre de charge vers la Scène Nord (45,7 % des documents et 45,1 % des billets)**. *Parade* : la clé composée `{SITE: 1, ID_PERSONNE: 1}` permet d'ajouter un second shard dans `NordZone` et de découper la plage sur `ID_PERSONNE` sans modifier la clé de sharding.
- **Risque 2 : dérive de la réplique de secours et des fragments CTAS**, ainsi que **tolérance limitée du kit TP** (1 seul membre de données par replica set MongoDB, comme constaté dans `L6_Justification_Sharding_CAP_PACELC.docx`). *Parade* : en production, remplacer les copies CTAS statiques par Oracle Data Guard / GoldenGate (ou vues matérialisées rafraîchies `REFRESH FAST`) et déployer chaque shard MongoDB en replica set de **3 nœuds (PSS)** avec `writeConcern: "majority"`.
- **Risque 3 : panne complète d'une scène.** La consultation des concerts survit via la réplique de secours (compromis **AP** assumé, fraîcheur potentiellement retardée), mais les ventes locales de la scène s'arrêtent.
- **Seuils de révision** : si un seul site/shard dépasse **60 % des documents** (45,7 % aujourd'hui sur Nord), nous ajouterons un shard dédié dans sa zone ou réévaluerons l'option C (`{ID_PERSONNE: "hashed"}` si la contrainte de localisation est levée) ; si la part d'opérations inter-sites dépasse **30 %** (6,25 % aujourd'hui), la fragmentation physique Oracle perdra son avantage de localité et nous reviendrons à **l'option A** (Oracle central haute disponibilité + VPD).

---

## 7. Volet RGPD

- **Données personnelles concernées** : dans les fragments Oracle `SPECTATEUR`, figurent `email`, `telephone`, `date_inscription` et `id_scene` ; les noms et prénoms restent dans `FESTIVAL.PERSONNE` au siège. Dans MongoDB (`festival.spectateurs`), la minimisation est vérifiée sur l'en-tête de `L6_Distribution/spectateurs_festival.csv` : seuls `ID_PERSONNE`, `DATE_INSCRIPTION`, `ID_SCENE` et `SITE` sont présents (**aucun nom, prénom, e-mail ni téléphone**).
- **Minimisation (qui voit quoi)** : `NORD_USER`, `SUD_USER` et `EST_USER` ne détiennent que les lignes de leur propre scène ; `CENTRAL_USER` consolide via `V_CONCERTS`, `V_BILLETS` et `V_SPECTATEURS` ; les analystes restent cantonnés à la vue anonymisée `V_BILLETS_CONSULT` (L5). Note de sécurité L6 : les privilèges `EXEMPT REDACTION POLICY` nécessaires aux copies CTAS d'administration doivent être restreints au seul compte d'exploitation technique et jamais accordés aux comptes métier.
- **Durée de conservation et mécanisme** : conservation des profils spectateurs **3 ans** après la dernière activité de billetterie (base légale : exécution du contrat / intérêt légitime de gestion client, à valider avec le DPO). Purge planifiée trimestrielle exécutée depuis la source `FESTIVAL`, répercutée sur les trois fragments Oracle et sur `festival.spectateurs` dans MongoDB.
- **Droit à l'effacement (copies, répliques et sauvegardes compris)** : les fragments L6 ayant été créés par CTAS sans réplication automatique, une demande d'effacement suit un **workflow orchestré vérifié** : (1) anonymisation/suppression dans `FESTIVAL.PERSONNE` et `FESTIVAL.SPECTATEUR`, (2) `DELETE` dans le fragment du site concerné (`NORD_USER`/`SUD_USER`/`EST_USER`), (3) `db.spectateurs.deleteOne({SITE, ID_PERSONNE})` dans MongoDB (routé vers un seul shard grâce à la clé, avec `writeConcern: "majority"` propagé aux membres secondaires du replica set ; vérification `0` document orphelin), (4) régénération/purge de toute copie de secours ou export CSV (`spectateurs_festival.csv` détruit après import en production). Les sauvegardes chiffrées (RMAN Oracle et snapshots MongoDB) expirent sous **30 jours** maximum (inscrit au registre des traitements).
- **Localisation et transferts** : chaque fragment Oracle et chaque zone MongoDB (`NordZone`, `SudZone`, `EstZone`) sont hébergés sur des serveurs situés dans l'Union européenne, sans transfert hors UE. En production, les Database Links (`nord_link`, `sud_link`, `est_link`, `donnees_link`) et les échanges `mongos ↔ shards` doivent être chiffrés par **TLS (TCPS / `net.tls.mode: requireTLS`)** avec certificats mutuels et stockage chiffré au repos (TDE / chiffrement disque), et les mots de passe des liens externalisés hors script SQL (Oracle Wallet / coffre-fort de secrets).

---

## 8. Liens

- `L6_Distribution/scripts/01_mesures_oracle.sql` à `06_verification_finale.sql`
- `L6_Distribution/preuves/logs/02_fragmentation_oracle.txt` à `05_sharding_mongodb.txt`
- `L6_Distribution/L6_Justification_Sharding_CAP_PACELC.docx`, `L6_Distribution/spectateurs_festival.csv`
- `L2_Chargement/M1.2_03_Controle.sql` (`C1`, `C5`, `C6`, `Q1`, `Q2`, `Q5`), `L3_Normalisation/operations_a_plat.zip`
- `L5_Performance_Securite/02_securite_objets.sql`, `03_securite_system.sql`, `ADR-01`, `ADR-03`
