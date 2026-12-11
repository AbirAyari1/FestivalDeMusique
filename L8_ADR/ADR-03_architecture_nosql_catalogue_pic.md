# ADR-03 · Combiner MongoDB et Redis pour le catalogue des concerts et les lectures au pic de mise en vente

**Statut :** accepté le 11/12/2026 (`L7_NoSQL/scripts/01_import_*.py` à `03_index_mongodb.py`).

## 1. Contexte

La consultation du programme du festival s'appuie sur trois requêtes récurrentes : concerts d'une scène, concerts d'une catégorie musicale et prochains concerts par date. Le catalogue (`L7_NoSQL/concerts.csv`) regroupe **816 concerts** du `2025-01-02 10:30:00` au `2026-12-31 21:00:00` (jauge totale : **1 448 167 places**, de 502 à 2 999 places par concert), répartis sur **3 scènes** (Scène Nord : 375, Scène Sud : 250, Scène Est : 191) et **5 catégories** (`électro` : 185, `classique` : 179, `rap` : 159, `rock` : 148, `jazz` : 145).

Lors de la mise en vente du **18/03/2026 (`C4` = 15 661 achats valides, 20 fois un jour habituel à 784 achats, jusqu'à 693 achats/heure)**, les consultations du catalogue précèdent les achats en lecture intensive sur des données peu modifiées. L'objectif est de décharger Oracle pour réserver son cache et ses verrous à `PKG_FORFAIT` (ADR-01).

**Contrainte imposée (à confirmer pour le groupe 04) :** absorber les consultations du catalogue au pic sans saturer la base transactionnelle et sans copier aucune donnée personnelle de spectateur dans les moteurs NoSQL publics.

## 2. Options envisagées

- **A. Oracle seul (`CONCERT` + index B-Tree + cache applicatif)** : garder la consultation du catalogue sur le SGBD relationnel unique déjà exploité pour la billetterie.
- **B. MongoDB + Redis (L7)** : **MongoDB** (`festival_l7.concerts`, 816 documents BSON + 3 index sur `id_scene`, `categorie`, `debut`) pour le catalogue documentaire et les filtres combinés ; **Redis** (`HASH concert:<id>`, `SET concerts:site:<id>`, `SET concerts:categorie:<cat>`, `ZSET concerts:par_date`) pour servir en mémoire les accès les plus fréquents au pic.
- **C. Elasticsearch seul** : moteur d'index inversés unique pour les filtres par scène/catégorie/date, les facettes et la recherche plein texte sur les libellés et fiches artistes.
- **D. Cassandra (tables orientées requêtes) ou Amazon DynamoDB** : tables dénormalisées par accès (`concerts_par_scene`, `concerts_par_categorie`, `concerts_par_date`) ou table managée DynamoDB avec index secondaires globaux (GSI).

## 3. Critères

| Critère | A · Oracle seul | B · MongoDB + Redis (L7) | C · Elasticsearch seul | D · Cassandra / DynamoDB |
|---|---|---|---|---|
| Cohérence | ++ (source unique ACID) | − (3 copies : Oracle, MongoDB, Redis ; cohérence éventuelle) | − (indexation *near-real-time*, refresh ≈ 1 s) | + (quorum réglable ; lecture forte possible sur DynamoDB) |
| Disponibilité au pic | − (lectures partagent le moteur avec `PKG_FORFAIT`) | ++ (lectures isolées d'Oracle ; Redis en mémoire) | + (cluster répliqué, sensible à la RAM JVM) | ++ (sans maître / multi-AZ) |
| Latence en lecture | + (table `CONCERT` petite, mais en concurrence avec `BILLET`) | ++ (accès RAM Redis + 3 index MongoDB vérifiés en L7) | + (rapide sur facettes/texte, plus lourd par clé) | + (rapide par partition, peu souple en ad hoc) |
| Volumétrie (816 concerts) | + (schéma figé pour de nouveaux attributs) | ++ (816 documents BSON ; catalogue complet en RAM Redis) | + (surdimensionné pour 816 fiches structurées) | − (1 table par requête ; lock-in sur DynamoDB) |
| Coût d'exploitation | ++ (0 moteur en plus) | − (2 moteurs NoSQL, dont MongoDB déjà opéré en L6) | − (cluster JVM à dimensionner et superviser) | −− (cluster ≥ 3 nœuds ou facturation cloud récurrente) |
| Sécurité, chiffrement | ++ (VPD, audit, TDE/TLS déjà actifs) | + (0 PII spectateur vérifié ; TLS, SCRAM et ACL Redis à activer en prod) | + (TLS et RBAC natifs) | + (chiffrement natif, région UE à imposer sur DynamoDB) |

## 4. Mesures

- **MongoDB (`L7_NoSQL/scripts/01_import_mongodb.py`, `03_index_mongodb.py`, `02_requetes_mongodb.py`, captures `6` à `8`, annexe L7)** : **816 documents** importés dans `festival_l7.concerts` ; 3 index créés (`id_scene_1`, `categorie_1`, `debut_1`, capture `8-index-mongodb.png`) ; 3 requêtes vérifiées : scène 4 = **191 concerts**, catégorie `jazz` = **145 concerts**, 5 concerts les plus anciens dès `2025-01-02 10:30:00`.
- **Redis (`01_import_redis.py`, `02_requetes_redis.py`, captures `1` à `5.3`, annexe L7)** : chargement via `pipeline(transaction=True)` de **816 `HASH`** (`concert:<id>`), **816 membres** dans `concerts:all` (`SCARD`) et **816 entrées** dans `concerts:par_date` (`ZCARD`). Résultats identiques à MongoDB et Oracle : `SMEMBERS concerts:site:4` = **191**, `SMEMBERS concerts:categorie:jazz` = **145**, `ZRANGE concerts:par_date 0 4` = mêmes 5 premiers concerts.
- **Référence Oracle (`L5_Performance_Securite/01_performance.sql`)** : sur Oracle, les lectures analytiques non indexées atteignent **2 142 à 2 156 blocs lus** ; sortir les lectures catalogue préserve le buffer cache pour `PKG_FORFAIT`.
- **Limite constatée (`L7_NoSQL/README.md` §4)** : aucun benchmark chiffré de latence en charge (ms / p95) n'a été exécuté sur le kit mono-nœud, et Cassandra, Elasticsearch et Neo4j n'ont été comparés que sur critères (`Comparaison_5_moteurs_NoSQL.md`). Un tir de charge (`redis-benchmark` / `k6`) reste nécessaire avant mise en production.

## 5. Décision

Nous choisissons **B (MongoDB pour le catalogue indexé + Redis en cache mémoire `HASH`/`SET`/`ZSET`)** parce qu'elle s'appuie sur MongoDB déjà déployé en L6, isole la billetterie Oracle pendant le pic du 18/03/2026 et évite d'exploiter un cluster Elasticsearch ou Cassandra pour 816 concerts structurés.

## 6. Conséquences et risques

- **Facile** : servir les filtres par scène (`191` concerts sur Est), par catégorie (`145` en jazz) et le tri chronologique (`ZRANGE`) sans toucher à Oracle ; enrichir les documents concerts dans MongoDB (artistes `JOUER`, liens médias) sans `ALTER TABLE`.
- **Difficile** : synchroniser **trois moteurs** (Oracle source de vérité, MongoDB, Redis). Les scripts L7 chargent par lots sans propagation automatique en cas de changement d'horaire, de prix ou d'annulation. De plus, `02_requetes_redis.py` exécute un `HGETALL` par concert en boucle (**pattern N+1** : 191 allers-retours réseau pour la scène 4).
- **Risque : dérive entre Oracle, MongoDB et Redis.** *Parade* : synchroniser chaque mise à jour de `CONCERT` par événements depuis Oracle (CDC / *outbox*) vers MongoDB et invalider/rafraîchir les clés Redis avec un TTL court.
- **Risque : appels N+1 et volatilité dans Redis.** *Parade* : grouper les `HGETALL` dans un `pipeline()` (1 aller-retour au lieu de 191) ; considérer Redis comme un cache reconstructible ou activer AOF/RDB en production.
- **Risque : champ `debut` non typé `Date` dans MongoDB.** `01_import_mongodb.py` stocke `debut` en chaîne de caractères (`"2025-01-02 10:30:00"`), ce qui empêche un index TTL MongoDB d'expirer. *Parade* : convertir `debut` en `datetime` (type BSON `Date`) avant de poser l'index TTL.
- **Seuils de révision** : si le catalogue reste sous **10 000 concerts** (816 aujourd'hui) et le trafic catalogue sous **500 req/s** au pic, nous simplifierons vers **A** (Oracle + cache HTTP) ; si un besoin de recherche plein texte floue apparaît au-delà de **50 000 fiches** (biographies, descriptions), nous passerons le frontal de recherche sur **C (Elasticsearch)**.

## 7. Volet RGPD

- **Données personnelles concernées** : aucune donnée personnelle de spectateur ne figure dans MongoDB (`festival_l7.concerts`) ni dans Redis (`concert:*`, `concerts:site:*`, `concerts:categorie:*`, `concerts:par_date`). Les 8 champs issus de `concerts.csv` (`id_concert`, `libelle`, `categorie`, `id_scene`, `debut`, `duree_minutes`, `capacite`, `prix_unitaire`) sont strictement publics. Toute extension future vers des fiches nominatives d'artistes (`ARTISTE`/`PERSONNE`) ou des sessions spectateurs Redis entrerait dans le périmètre RGPD.
- **Minimisation (qui voit quoi)** : accès en lecture seule pour le site public ; comptes dédiés pour l'ingestion (`01_import_*.py`). En production, cloisonnement par ACL Redis 7 (`~concert:*` en lecture seule, séparé d'un éventuel préfixe `~session:*`) et rôles RBAC MongoDB limités à `festival_l7`.
- **Durée de conservation** : concerts archivés **1 an** après `debut` dans MongoDB via un index TTL (`expireAfterSeconds: 31536000`) après conversion de `debut` en BSON `Date`. Dans Redis, expiration systématique par `EXPIRE` (**24 h** pour le cache catalogue ; **30 min** pour d'éventuelles sessions futures).
- **Droit à l'effacement** : en cas de retrait d'un concert ou d'effacement d'une donnée personnelle d'artiste/session ajoutée ultérieurement : (1) mise à jour dans Oracle, (2) `deleteOne` dans MongoDB (`writeConcern: "majority"`, propagé aux secondaires et aux 3 index), (3) `DEL concert:<id>` + `SREM` (`concerts:site:*`, `concerts:categorie:*`, `concerts:all`) + `ZREM concerts:par_date` dans Redis (propagé aux réplicas + `BGREWRITEAOF`), et (4) expiration des sauvegardes sous **30 jours**.
- **Localisation et transferts** : instances MongoDB et Redis hébergées dans l'Union européenne, sans transfert hors UE. Le kit TP (`localhost:27022`, `localhost:6379`) tournant sans authentification ni TLS, la production impose SCRAM-SHA-256 (MongoDB), ACL/mot de passe (Redis), chiffrement TLS en transit et chiffrement disque au repos.

## 8. Liens

`L7_NoSQL/README.md`, `L7_NoSQL/Comparaison_5_moteurs_NoSQL.md`, `L7_NoSQL/concerts.csv`, `L7_NoSQL/scripts/01_import_mongodb.py`–`03_index_mongodb.py`, `01_import_redis.py`, `02_requetes_redis.py`, `L7_NoSQL/preuves/captures/` (`1` à `8`), `L2_Chargement/M1.2_03_Controle.sql` (`C4`, `Q10`), `L5_Performance_Securite/01_performance.sql`, `ADR-01`, `ADR-02`.
