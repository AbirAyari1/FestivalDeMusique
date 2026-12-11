# ADR-01 · Garantir le forfait multi-scènes « tout ou rien » dans un package Oracle avec verrouillage ordonné

**Statut :** accepté le 07/12/2026 (`L4_Fiabilite/01_fiabilite.sql`, indexé en `L5_Performance_Securite/01_performance.sql`).

## 1. Contexte

La billetterie vend des billets simples et des forfaits multi-scènes (2 à 4 concerts reliés par `BILLET.id_billet_groupe`). Selon les règles de gestion 7 et 14 (`L1_Modele/regles_de_gestion.md`), un forfait est enregistré en entier ou pas du tout, et la somme des places payées (`statut = 'PAYE'`) ne doit jamais dépasser `CONCERT.capacite`.

Sur nos données (`donnees_groupe_04.zip` : 816 concerts, 21 872 spectateurs `C1`, 51 277 203 € de CA confirmé `C5`, soit 51 268 487 € sur `BILLET` dédoublonné), le risque est concret :
- **384 589 opérations valides**, dont **354 970 confirmées (`C3`)** et 384 542 chargées dans `BILLET` après rejet des 47 doublons exacts.
- **2 712 opérations groupées valides** (924 de 2 billets, 910 de 3, 878 de 4 = **8 090 billets**), dont **1 908 engagent au moins deux scènes (`C8`, 70,4 %)**.
- **Pic de mise en vente (`C4`, `Q10`)** : **15 661 opérations le 18/03/2026** (4,07 % de l'activité totale en une journée, soit 20 fois le deuxième jour à 784 opérations), jusqu'à **693 opérations/heure**, **25 opérations/minute** et **9 achats dans la même minute sur un même concert** (concert 82 à 19 h 30).
- **30 concerts déjà en sur-réservation (`C7`)** de 1 à 3 places dans les CSV (ex. `Q4` : Concert jazz 3 à 739/737 places, Concert électro 60 à 879/876, Concert rap 144 à 1 504/1 501).

**Contrainte imposée (à confirmer pour le groupe 04) :** aucune sur-réservation ni forfait partiel au pic du 18/03/2026, tout en isolant les coordonnées des spectateurs (`PERSONNE`, `SPECTATEUR`) par site et selon les rôles.

## 2. Options envisagées

- **A. Package PL/SQL `PKG_FORFAIT` sur Oracle central** : transaction unique avec `SAVEPOINT sp_forfait`, verrou `SELECT ... FOR UPDATE` sur chaque ligne `CONCERT` triée par `id_concert` croissant (évite les interblocages), recomptage indexé des places payées, puis `ROLLBACK TO SAVEPOINT` à la moindre erreur ; complété par `TRG_BILLET_AUDIT`, `TRG_BILLET_DATE` et `TRG_BILLET_TRANSITION`.
- **B. Transaction distribuée 2PC sur les fragments Oracle par site (L6)** : insertion de chaque billet dans le schéma de sa scène (`NORD_USER`, `SUD_USER`, `EST_USER`) via les Database Links (`nord_link`, `sud_link`, `est_link`), validée en deux phases.
- **C. Transactions multi-documents MongoDB (cluster shardé ou MongoDB Atlas)** : compteur de places restantes sur chaque document concert, décrémenté conditionnellement dans une transaction multi-shards.
- **D. Compteurs atomiques dans Redis (script Lua) + écriture asynchrone dans Oracle** : décrémentation des places en mémoire pendant le pic, puis insertion différée des billets dans Oracle.

## 3. Critères

| Critère | A · Package PL/SQL Oracle | B · 2PC sur fragments Oracle | C · MongoDB / Atlas | D · Redis Lua + différé |
|---|---|---|---|---|
| Cohérence | ++ (`ORA-20002` mesuré, 0 billet partiel) | ++ (2PC natif, verrous réseau) | + (ACID multi-shards, coordinateur) | − (divergence possible Redis/Oracle après panne) |
| Disponibilité | − (instance centrale unique) | −− (un site coupé bloque les 1 908 forfaits : `ORA-28000` en L6) | + (replica sets, bascule primaire) | ++ (absorbe le pic si Oracle ralentit) |
| Latence au pic (693 ops/h) | + (recomptage en 4 blocs en L5 ; attente limitée au même concert) | − (allers-retours DB Links + 2PC entre 2 à 3 sites) | + (échanges inter-shards / réseau cloud) | ++ (en mémoire) |
| Volumétrie (384 542 billets) | ++ (`BILLET` ≈ 2 100 blocs, 9 achats/min max sur 1 concert) | + (volume réparti 45/31/24 %) | ++ (sharding horizontal ; dépendance fournisseur si Atlas) | ++ (816 compteurs en RAM) |
| Coût d'exploitation | ++ (moteur déjà en place) | − (4 schémas, 4 liens, transactions en doute) | − (cluster shardé ou coût mensuel Atlas) | − (double moteur + file de rattrapage) |
| Sécurité, chiffrement | ++ (VPD, Data Redaction, audit unifié L5, TDE + TLS) | + (TCPS à configurer sur chaque lien) | + (TLS/chiffrement Atlas, localisation UE à imposer) | − (ACL + TLS à activer ; éviter les PII en RAM) |

## 4. Mesures

- **Concurrence (`L4_Fiabilite/02_session_A.sql`, `03_session_B.sql`, annexe L4)** : sur le concert de test `900001` (10 places), les sessions A et B achètent 6 places chacune. Avec `acheter_forfait_sans_verrou`, les deux valident : **12 places vendues pour 10** (+2). Avec `acheter_forfait` (`FOR UPDATE`), B attend le `COMMIT` de A puis reçoit **`ORA-20002` (sur-réservation refusée)** ; il reste 6 places payées et 4 disponibles.
- **Tout ou rien et triggers (`L4_Fiabilite/01_fiabilite.sql` §7, annexe L4)** : les 11 tests automatiques couvrent le forfait valide Nord+Sud (`T1`), le journal `AUDIT_BILLET` (`T2`), le refus en `-20002` avec annulation du premier billet sur `900001` (`T3`–`T4`), les triggers `TRG_BILLET_TRANSITION` (`-20010`, `-20012`) et `TRG_BILLET_DATE` (`-20011`), et l'absence de ligne d'audit pour le forfait annulé (`T11` : 3 lignes retenues).
- **Coût du recomptage (`L5_Performance_Securite/01_performance.sql`, commit `87ca66d`, annexe L5)** : `R3` (`places_restantes`) passe de **396 à 4 blocs lus** grâce à l'index couvrant `IX_BILLET_CONCERT_STATUT_PLACES (id_concert, statut, nb_places)`. Dans le même script, `R1` (pic du 18/03/2026) passe de **2 142 à 52 blocs**, `R2` de **2 139 à 1 317** et `MV_CA_SITE_CATEGORIE` de **2 156 à 2 blocs**.
- **Panne d'un site (`L6_Distribution/preuves/logs/04_panne_reprise_oracle.txt`, annexe L6)** : `NORD_USER` verrouillé renvoie **`ORA-28000`**. Avec l'option B, tout forfait touchant la Scène Nord (45,1 % des billets) échouerait.

## 5. Décision

Nous choisissons **A (`PKG_FORFAIT` sur Oracle central avec `SELECT ... FOR UPDATE` ordonné et index couvrant L5)** parce qu'elle garantit l'atomicité des 1 908 forfaits multi-scènes et le respect des jauges pour 4 blocs lus par concert, sans dépendre de la disponibilité simultanée des trois sites (option B) ni risquer un décalage entre Redis et Oracle (option D).

## 6. Conséquences et risques

- **Facile** : garantir le tout ou rien en une transaction ACID, éviter les interblocages entre forfaits croisés (tri `ORDER BY id_concert`), auditer les mouvements dans `AUDIT_BILLET` et conserver le cloisonnement L5 (VPD, masquage, audit unifié).
- **Difficile** : tout canal de vente (web, guichet, revendeur) doit obligatoirement passer par `PKG_FORFAIT` (un `INSERT` direct contournerait le verrou sur `CONCERT`) ; la base centrale reste un point de passage obligé pour chaque vente.
- **Risque : contention sur un concert très demandé** (`enq: TX - row lock contention`). *Parade* : exécuter `PKG_FORFAIT` dans une transaction courte (`COMMIT` immédiat, jamais de verrou maintenu pendant le paiement bancaire externe).
- **Risque : panne de la base centrale** (point unique de panne). *Parade* : Oracle Data Guard synchrone en production (bascule automatique) et sauvegardes RMAN chiffrées.
- **Seuil de révision** : si la charge dépasse **100 achats/seconde sur un même concert** (0,15/s mesuré au pic : 9 achats/min) ou si l'attente sur verrou dépasse **500 ms au p95**, nous reprendrons **l'option D** en ajoutant un sas de pré-réservation Redis (TTL 10 min) devant `PKG_FORFAIT`.

## 7. Volet RGPD

- **Données personnelles concernées** : `BILLET` ne stocke que `id_spectateur` ; les noms et prénoms restent dans `PERSONNE` et les coordonnées (`email`, `telephone`, `date_inscription`, `id_scene`) dans `SPECTATEUR`. `AUDIT_BILLET` trace uniquement le compte BD (`utilisateur`), `id_session` et `id_billet`.
- **Minimisation (qui voit quoi)** : mise en place et prouvée en L5 (`02_securite_objets.sql`, `03_securite_system.sql`, `04_preuves.sql`). `CONSULTANT` (`ROLE_CONSULTATION`) ne lit que `V_BILLETS_CONSULT` sans nom, e-mail ni téléphone (`ORA-00942` sur les tables). `SITE_NORD`, `SITE_SUD` et `SITE_EST` (`ROLE_SITE`) sont limités à leur scène par la VPD (`F_VPD_SITE`), n'ont aucun droit sur `PERSONNE`, voient `telephone` et `email` masqués (`R_SPECTATEUR_CONTACT` : `0612******`, `xxxx@domaine`), et leurs lectures de `SPECTATEUR` sont journalisées (`POL_LECTURE_SPECTATEURS`).
- **Durée de conservation** : base légale contrat (billetterie) et obligation légale (comptabilité), à valider avec le DPO. Comptes spectateurs conservés **3 ans** après le dernier achat (purge `DBMS_SCHEDULER`), lignes comptables `BILLET` conservées **10 ans** sous identifiant anonymisé, journaux `AUDIT_BILLET` et `UNIFIED_AUDIT_TRAIL` purgés après **1 an** (`DBMS_AUDIT_MGMT`).
- **Droit à l'effacement** : anonymisation dans `PERSONNE` et effacement des coordonnées dans `SPECTATEUR` (les billets comptables restent rattachés à un identifiant anonyme), puis répercussion dans les fragments Oracle L6 (`NORD_USER`, `SUD_USER`, `EST_USER`) et suppression dans MongoDB (`festival.spectateurs`, ADR-02). Les tables d'import `STG_*` et `W_BILLETS` sont vidées après chargement et les sauvegardes RMAN chiffrées expirent sous **30 jours** (délai inscrit au registre des traitements).
- **Localisation et transferts** : serveur hébergé dans l'Union européenne, sans transfert hors UE ; connexions chiffrées en transit (TLS/TCPS) et fichiers chiffrés au repos (TDE sur tablespaces et sauvegardes RMAN).

## 8. Liens

`L1_Modele/regles_de_gestion.md`, `L2_Chargement/M1.2_03_Controle.sql` (`C3`, `C4`, `C5`, `C7`, `C8`, `Q4`, `Q10`), `L4_Fiabilite/01_fiabilite.sql`–`03_session_B.sql`, `L5_Performance_Securite/01_performance.sql`–`04_preuves.sql`, `L6_Distribution/preuves/logs/04_panne_reprise_oracle.txt`, `ADR-02`, `ADR-03`.
