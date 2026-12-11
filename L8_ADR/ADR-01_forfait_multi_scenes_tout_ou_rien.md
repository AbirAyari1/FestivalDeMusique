# ADR-01 · Garantir le forfait multi-scènes « tout ou rien » et le respect des jauges dans un package PL/SQL Oracle avec verrouillage ordonné

**Statut :** accepté le 11/12/2026 (implémenté dans `L4_Fiabilite/01_fiabilite.sql` et optimisé en `L5_Performance_Securite/01_performance.sql`).

> **[Contrainte imposée — à confirmer pour le Groupe 04]** : en l'absence de contrainte spécifique consignée dans le dépôt, cet ADR retient l'hypothèse cohérente avec L4–L6 : **zéro sur-réservation et atomicité stricte sur les forfaits multi-scènes au pic de mise en vente, tout en garantissant la minimisation et l'isolation par site des données personnelles des spectateurs**.

---

## 1. Contexte

La billetterie du Festival de Musique vend des billets individuels et des **forfaits multi-scènes** (2 à 4 concerts combinés, reliés par la clé étrangère réflexive `BILLET.id_billet_groupe`). Deux règles de gestion critiques s'appliquent (`L1_Modele/regles_de_gestion.md`, règles 7 et 14) : un forfait doit être enregistré en entier ou annulé en entier (*« tout ou rien »*), et le cumul des places confirmées (`statut = 'PAYE'`) d'un concert ne doit jamais dépasser `CONCERT.capacite`.

Les volumes mesurés sur nos données (`donnees_groupe_04.zip`, 816 concerts sur les scènes Nord, Sud et Est, 21 872 spectateurs `C1`, 51 277 203 € de chiffre d'affaires confirmé `C5`) montrent une exposition réelle à la concurrence et aux incohérences :
- **384 589 opérations valides** dont **354 970 confirmées (`C3`)** (384 542 chargées dans `BILLET` après rejet des 47 doublons exacts concentrés pendant la mise en vente).
- **2 712 opérations groupées valides** (924 de 2 billets, 910 de 3 billets, 878 de 4 billets, soit **8 090 billets**), dont **1 908 engagent au moins deux scènes (`C8`, 70,4 %)**.
- **Pic de mise en vente (`C4` / `Q10`)** : **15 661 opérations valides le 18/03/2026** (4,07 % de l'activité totale sur une seule journée, soit **20×** le deuxième jour le plus chargé à 784 opérations). La charge culmine à **693 opérations/heure** (23h), **25 opérations/minute** au global et jusqu'à **9 achats dans la même minute sur un seul concert** (concert 82 à 19h30).
- **Défaut déjà présent dans la source (`C7` / `Q4`)** : **30 concerts sont déjà en sur-réservation** de 1 à 3 places (ex. *Concert jazz 3* à 739/737 places = 100,3 %, *Concert électro 60* à 879/876 = 100,3 %, *Concert rap 144* à 1 504/1 501 = 100,2 %), preuve que la contention sans verrouillage produit des dépassements réels.

**Contrainte imposée [à confirmer] :** l'architecture transactionnelle doit empêcher toute sur-réservation et tout forfait partiel au pic du 18/03/2026 sans exposer les coordonnées des spectateurs (`PERSONNE`/`SPECTATEUR`) aux opérateurs non autorisés ni aux autres scènes.

---

## 2. Options envisagées

- **A. Package PL/SQL `PKG_FORFAIT` sur la base Oracle centrale** : une transaction unique avec `SAVEPOINT sp_forfait`, verrouillage pessimiste `SELECT ... FOR UPDATE` des lignes `CONCERT` triées par `id_concert` croissant (prévention des interblocages), recomptage des places payées via index couvrant (`IX_BILLET_CONCERT_STATUT_PLACES`), insertion des billets puis `ROLLBACK TO SAVEPOINT` à la moindre erreur ; complété par trois triggers (`TRG_BILLET_AUDIT`, `TRG_BILLET_DATE`, `TRG_BILLET_TRANSITION`).
- **B. Transaction distribuée 2PC sur les fragments Oracle par site (L6)** : écriture directe de chaque billet dans le schéma de sa scène (`NORD_USER`, `SUD_USER`, `EST_USER`) à travers les Database Links (`nord_link`, `sud_link`, `est_link`), coordonnée par validation en deux phases.
- **C. Transactions multi-documents MongoDB (cluster shardé ou service managé MongoDB Atlas)** : stockage d'un compteur de places disponibles sur chaque document `concert`, décrémenté de façon conditionnelle dans une session transactionnelle multi-shards.
- **D. Sas de pré-réservation atomique dans Redis (script Lua en mémoire) + écriture différée dans Oracle** : décrémentation atomique de compteurs `jauge:concert:<id>` dans Redis au pic, puis persistance asynchrone des billets dans Oracle (modèle *write-behind*).

---

## 3. Critères

| Critère | A · Package PL/SQL Oracle (`FOR UPDATE`) | B · 2PC sur fragments Oracle | C · MongoDB / Atlas multi-shards | D · Redis Lua + persistance différée |
|---|---|---|---|---|
| **Cohérence (ACID / jauge)** | **++** (test L4 : `ORA-20002`, 0 billet partiel, 11/11 tests OK) | **++** (2PC natif, mais verrous maintenus sur liens réseau) | **+** (ACID multi-shards depuis 4.2, surcoût coordinateur) | **−** (risque de divergence Redis/Oracle en cas de crash avant flush) |
| **Disponibilité** | **−** (instance centrale unique ; SPOF sans Data Guard) | **−−** (panne d'un seul site bloque les 1 908 forfaits : `ORA-28000` mesuré en L6) | **+** (replica sets + bascule primaire) | **++** (absorbe le pic même si Oracle ralentit) |
| **Latence au pic (693 ops/h)** | **+** (recomptage réduit de 396 → 4 blocs en L5 ; attente limitée à un même concert) | **−** (allers-retours DB Links + 2PC entre 2 à 3 scènes) | **+** (latence réseau inter-shards / cloud Atlas) | **++** (décrémentation en mémoire < 1 ms) |
| **Volumétrie (384 542 billets)** | **++** (`BILLET` ≈ 2 100 blocs ; 9 achats/min max sur 1 concert) | **+** (volume réparti 45/31/24 %, mais coût 2PC) | **++** (sharding horizontal ; dépendance fournisseur si Atlas) | **++** (816 compteurs en RAM = quelques Ko) |
| **Coût d'exploitation** | **++** (moteur déjà en place ; 0 composant additionnel) | **−** (4 schémas, 4 DB Links, surveillance transactions *in-doubt*) | **−** (cluster shardé ou abonnement Atlas + verrouillage fournisseur) | **−** (double système + file de réconciliation + gestion d'échecs) |
| **Sécurité & chiffrement** | **++** (VPD `F_VPD_SITE`, Data Redaction, Audit unifié L5, TDE au repos + TLS en transit) | **+** (chiffrement TCPS à activer sur chaque DB Link) | **+** (TLS/chiffrement Atlas OK, mais vigilance localisation UE / Cloud Act) | **−** (ACL + TLS à durcir ; données sensibles à éviter en RAM) |

---

## 4. Mesures

1. **Reproduction et correction de l'anomalie de concurrence (`L4_Fiabilite/02_session_A.sql`, `03_session_B.sql`, annexe L4)** : sur le concert de test `900001` (capacité 10 places), les sessions A et B achètent simultanément 6 places chacune.
   - Avec `PKG_FORFAIT.acheter_forfait_sans_verrou` : les deux transactions valident ; **12 places vendues pour 10** (dépassement `+2`), reproduisant le phénomène des 30 concerts sur-réservés de `C7`.
   - Avec `PKG_FORFAIT.acheter_forfait` (`SELECT ... FOR UPDATE`) : la session B reste en attente sur la ligne `CONCERT 900001` jusqu'au `COMMIT` de A, puis recompte et reçoit **`ORA-20002 : Sur-réservation refusée`**. Résultat final : **6 places payées, 4 restantes**.
2. **Vérification du « tout ou rien » et des triggers (`L4_Fiabilite/01_fiabilite.sql` §7, annexe L4)** : les 11 tests automatiques valident l'ensemble des invariants :
   - `T3` / `T4` : un forfait sur les concerts `900001` (3 places) + `900002` (5 places alors qu'il en reste 4) échoue en `-20002` ; le `ROLLBACK TO SAVEPOINT sp_forfait` annule le billet déjà inséré sur `900001` (qui reste à 2 places).
   - `T5` (`-20010`), `T6` (`-20012`), `T7` (`-20011`) : les triggers empêchent la réactivation d'un billet annulé, l'ajout de places hors package et l'achat après le début du concert (qui corrige les 96 rejets de `C2`).
   - `T11` : `AUDIT_BILLET` ne contient que 3 lignes valides (2 `INSERT` + 1 `UPDATE`) et **0 ligne pour le forfait refusé**.
3. **Coût mesuré du recomptage de capacité (`L5_Performance_Securite/01_performance.sql`, commit `87ca66d`, annexe L5)** :
   - Requête `R3` (`NVL(SUM(nb_places), 0)` dans `PKG_FORFAIT.places_restantes`) : passage de **396 blocs lus à 4 blocs lus** (−99 %) grâce à l'index couvrant `IX_BILLET_CONCERT_STATUT_PLACES (id_concert, statut, nb_places)` (suppression du `TABLE ACCESS BY INDEX ROWID`).
   - En complément, l'index `IX_BILLET_DATE_MONTANT` réduit la requête du pic du 18/03/2026 (`R1`) de **2 142 à 52 blocs**, et `MV_CA_SITE_CATEGORIE` réduit l'agrégation CA par site/catégorie de **2 156 à 2 blocs**, libérant le cache Oracle pour les transactions.
4. **Impact d'une panne de site sur l'option B (`L6_Distribution/preuves/logs/04_panne_reprise_oracle.txt`, annexe L6)** : le verrouillage de `NORD_USER` provoque immédiatement **`ORA-28000 : account is locked`**. En 2PC (option B), tout forfait multi-scènes incluant la Scène Nord (45,1 % des billets) échouerait ou resterait bloqué en transaction *in-doubt*.

---

## 5. Décision

Nous choisissons **l'option A (`PKG_FORFAIT` sur Oracle central avec `SELECT ... FOR UPDATE` ordonné par `id_concert` et index couvrant L5)** parce qu'elle garantit mathématiquement l'atomicité des 1 908 forfaits multi-scènes et l'absence de sur-réservation avec seulement **4 blocs lus** par contrôle de jauge, sans subir les coupures inter-sites de l'option B (`ORA-28000`) ni le risque de dérive comptable de l'option D.

---

## 6. Conséquences et risques

- **Ce qui devient facile** : garantir le « tout ou rien » et la cohérence des jauges en une seule transaction ACID ; prévenir les interblocages (*deadlocks*) entre deux forfaits croisés (Nord+Sud et Sud+Nord) grâce au tri déterministe `ORDER BY id_concert` ; tracer automatiquement toute écriture dans `AUDIT_BILLET` tout en bénéficiant de la VPD, du masquage et de l'audit unifié déjà configurés en L5.
- **Ce qui devient difficile** : toute évolution de schéma sur `BILLET` ou ajout de canal de vente (guichet mobile, partenaire revendeur) doit impérativement passer par `PKG_FORFAIT` (un `INSERT` direct contournerait le verrou `CONCERT`, même si `TRG_BILLET_DATE` et `TRG_BILLET_TRANSITION` bloquent les abus sur `UPDATE`). De plus, l'instance centrale reste un point de passage obligé pour les ventes.
- **Risque 1 : contention sur un concert très populaire** (attente `enq: TX - row lock contention` sur la ligne `CONCERT`). *Parade* : transactions les plus courtes possibles (`COMMIT` immédiat après `PKG_FORFAIT`, jamais de verrou maintenu pendant la saisie bancaire externe) et lecture de jauge en 4 blocs via `IX_BILLET_CONCERT_STATUT_PLACES`.
- **Risque 2 : indisponibilité de la base centrale** (SPOF). *Parade* : déploiement en production avec Oracle Data Guard synchrone (mode *Max Availability*, bascule automatique Fast-Start Failover) et sauvegardes RMAN chiffrées.
- **Seuil de révision** : si la contention dépasse **100 achats/seconde sur un même concert** (contre 9 achats/min mesurés, soit 0,15/s) ou si la latence d'attente sur verrou dépasse **500 ms au p95** lors d'une mise en vente, nous introduirons **l'option D** (file d'attente / pré-réservation Redis Lua avec TTL de 10 minutes, confirmée ensuite par `PKG_FORFAIT`).

---

## 7. Volet RGPD

- **Données personnelles concernées** : `BILLET` ne porte que l'identifiant pseudonyme `id_spectateur` (aucun nom, e-mail ni téléphone) ; les données nominatives restent isolées dans `PERSONNE` (`nom`, `prenom`) et `SPECTATEUR` (`email`, `telephone`, `date_inscription`, `id_scene`). Le journal `AUDIT_BILLET` enregistre l'identifiant technique `utilisateur` (compte applicatif/BD), `id_session` et `id_billet` (sans PII directe).
- **Minimisation (qui voit quoi)** : appliquée et vérifiée en L5 (`02_securite_objets.sql`, `03_securite_system.sql`, `04_preuves.sql`). Les analystes (`ROLE_CONSULTATION` / `CONSULTANT`) n'accèdent qu'à la vue `V_BILLETS_CONSULT` (sans nom, prénom, e-mail ni téléphone ; `ORA-00942` sur `PERSONNE`/`SPECTATEUR`/`BILLET`). Les gestionnaires de site (`ROLE_SITE` : `SITE_NORD`, `SITE_SUD`, `SITE_EST`) sont filtrés à leur seule scène par la VPD (`F_VPD_SITE`), n'ont aucun accès à `PERSONNE` (`ORA-00942`), voient `telephone` et `email` masqués par Oracle Data Redaction (`R_SPECTATEUR_CONTACT` : `0612******`, `xxxx@domaine`), et toute lecture sur `SPECTATEUR` est tracée par l'audit unifié (`POL_LECTURE_SPECTATEURS`).
- **Durée de conservation et mécanisme** : base légale **exécution du contrat** (billetterie) et **obligation légale** (comptabilité). Conservation des comptes spectateurs **3 ans** après le dernier billet (purge planifiée par `DBMS_SCHEDULER`), **10 ans** pour les pièces comptables `BILLET` après anonymisation (`id_spectateur` remplacé par un compte technique anonyme), et **1 an** pour `AUDIT_BILLET` et `UNIFIED_AUDIT_TRAIL` (purge glissante mensuelle via `DBMS_AUDIT_MGMT`).
- **Droit à l'effacement (copies, répliques et sauvegardes compris)** : une demande d'effacement déclenche une procédure coordonnée qui (1) anonymise `PERSONNE` et supprime/vide `email`/`telephone` dans `SPECTATEUR` (en conservant l'intégrité comptable de `BILLET` sous identifiant anonymisé), (2) propage l'effacement aux fragments Oracle L6 (`NORD_USER`, `SUD_USER`, `EST_USER`), (3) supprime le document correspondant dans MongoDB (`festival.spectateurs`, ADR-02), (4) exclut les exports CSV intermédiaires (tables `STG_*` et `W_BILLETS` vidées après chargement ; fichier `L3_Normalisation/operations_a_plat.zip` hors production). Dans les sauvegardes chiffrées RMAN, les données disparaissent à expiration de la fenêtre de rétention (**30 jours**), délai consigné au registre des traitements.
- **Localisation et transferts** : base hébergée sur serveur dans l'Union européenne (aucun transfert hors UE, contrairement au risque Cloud Act d'un service cloud non souverain). Chiffrement des connexions clients/applicatifs par **TLS (Oracle Native Network Encryption / TCPS)** en transit et **Transparent Data Encryption (TDE)** au repos (tablespaces + sauvegardes RMAN).

---

## 8. Liens

- `L1_Modele/regles_de_gestion.md`, `L1_Modele/01_creation_tables.sql`
- `L2_Chargement/M1.2_03_Controle.sql` (`C3`, `C4`, `C5`, `C7`, `C8`, `Q4`, `Q10`)
- `L4_Fiabilite/01_fiabilite.sql`, `02_session_A.sql`, `03_session_B.sql`
- `L5_Performance_Securite/01_performance.sql`, `02_securite_objets.sql`, `03_securite_system.sql`, `04_preuves.sql`
- `L6_Distribution/preuves/logs/04_panne_reprise_oracle.txt`, `ADR-02`, `ADR-03`
