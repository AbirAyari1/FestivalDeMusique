# ADR-03 · Combiner MongoDB et Redis pour le catalogue des concerts et les accès rapides au pic de mise en vente

**Statut :** accepté le 11/12/2026 (implémenté dans `L7_NoSQL/scripts/01_import_*.py` à `03_index_mongodb.py` et comparé dans `L7_NoSQL/Comparaison_5_moteurs_NoSQL.md`).

> **[Contrainte imposée — à confirmer pour le Groupe 04]** : en l'absence de contrainte spécifique consignée dans le dépôt, cet ADR applique la même double hypothèse que ADR-01 et ADR-02 : **absorber les pics de consultation lors de la mise en vente (`C4`) sans dégrader la billetterie transactionnelle Oracle (`PKG_FORFAIT`), tout en garantissant l'absence de donnée personnelle de spectateur dans les moteurs NoSQL de consultation publique**.

---

## 1. Contexte

Avant d'acheter un billet ou un forfait multi-scènes (ADR-01), les spectateurs consultent intensivement la programmation du festival selon trois accès récurrents : **concerts d'une scène donnée**, **concerts d'un genre musical** et **prochains concerts par ordre chronologique**. Le catalogue (`L7_NoSQL/concerts.csv`) comporte **816 concerts** planifiés du `2025-01-02 10:30:00` au `2026-12-31 21:00:00`, pour une jauge cumulée de **1 448 167 places** (capacités de 502 à 2 999 places), répartis entre **3 scènes** (Scène Nord : 375, Scène Sud : 250, Scène Est : 191) et **5 catégories** (`électro` : 185, `classique` : 179, `rap` : 159, `rock` : 148, `jazz` : 145).

Lors du pic de mise en vente du **18/03/2026 (`C4` = 15 661 achats valides, soit 20× un jour normal à 784 achats et jusqu'à 693 achats/heure)**, les consultations de programmation précèdent et multiplient le nombre d'achats effectifs (fort ratio lecture/écriture sur des données quasi statiques). L'enjeu est de décharger Oracle de ces lectures répétitives pour réserver son buffer cache et ses verrous à `PKG_FORFAIT`, tout en préparant l'évolution future vers des fiches concerts enrichies (line-up d'artistes, métadonnées variables).

**Contrainte imposée [à confirmer] :** découpler les lectures catalogue du moteur transactionnel au pic sans exposer aucune donnée personnelle de spectateur (`PERSONNE`/`SPECTATEUR`) dans le frontal de consultation, et en conservant l'hébergement dans l'Union européenne.

---

## 2. Options envisagées

- **A. Tout dans Oracle (catalogue sur la table `CONCERT` + vues matérialisées L5 + cache applicatif)** : conserver un seul SGBD relationnel pour les ventes et la consultation de la programmation, en s'appuyant sur des index B-Tree sur `(id_scene, debut)` et `(categorie, debut)`.
- **B. Architecture polyglotte MongoDB + Redis (L7)** :
  - **MongoDB** (`festival_l7.concerts`, 816 documents BSON + 3 index sur `id_scene`, `categorie`, `debut`) pour le stockage documentaire flexible du catalogue et les requêtes filtrées/combinées.
  - **Redis** en frontal mémoire (`HASH concert:<id>`, `SET concerts:site:<id>`, `SET concerts:categorie:<cat>`, `ZSET concerts:par_date` scoré par timestamp Unix) pour les lectures les plus fréquentes au pic.
- **C. Elasticsearch dédié au catalogue et à la recherche** : un seul moteur NoSQL basé sur des index inversés couvrant à la fois les filtres par scène/catégorie/date, les agrégations par facettes et la recherche plein texte floue sur les libellés et descriptions d'artistes.
- **D. Base colonnes larges Cassandra (tables orientées requêtes) ou service cloud managé Amazon DynamoDB** : modélisation dénormalisée par accès (`concerts_par_scene`, `concerts_par_categorie`, `concerts_par_date`) ou table DynamoDB avec *Global Secondary Indexes* (GSI) facturée à la requête.

---

## 3. Critères

| Critère | A · Oracle seul | B · MongoDB + Redis (L7) | C · Elasticsearch seul | D · Cassandra / DynamoDB |
|---|---|---|---|---|
| **Cohérence** | **++** (source unique ACID, zéro dérive) | **−** (données dupliquées dans 3 moteurs : Oracle, MongoDB, Redis ; cohérence éventuelle) | **−** (indexation *near-real-time*, refresh ≈ 1 s) | **+** (quorum réglable ; cohérence forte optionnelle DynamoDB) |
| **Disponibilité au pic** | **−** (concurrence directe avec les transactions `PKG_FORFAIT` sur le même moteur) | **++** (lectures découplées d'Oracle ; Redis absorbe les rafales en RAM) | **+** (cluster répliqué, mais JVM sensible aux pics mémoire) | **++** (sans maître / multi-AZ managé) |
| **Latence en lecture** | **+** (table `CONCERT` petite ≈ quelques blocs, mais partagée avec les écritures `BILLET`) | **++** (structures en mémoire Redis `SMEMBERS`/`ZRANGE` + 3 index MongoDB vérifiés en L7) | **+** (très rapide sur facettes/full-text, plus lourd sur lecture directe par clé) | **+** (accès par clé de partition rapide, requêtes ad hoc rigides) |
| **Volumétrie & flexibilité** | **+** (schéma rigide : ajouts d'attributs artistes/médias = `ALTER TABLE`) | **++** (schéma documentaire BSON flexible ; 816 concerts tiennent intégralement en RAM Redis) | **++** (adapté à la recherche texte, surdimensionné pour 816 docs structurés) | **−** (surdimensionné pour 816 concerts ; 1 table par requête ; lock-in si DynamoDB) |
| **Coût d'exploitation** | **++** (0 moteur supplémentaire) | **−** (2 moteurs NoSQL en plus d'Oracle ; MongoDB déjà exploité en L6) | **−** (cluster JVM gourmand en RAM + supervision dédiée) | **−−** (cluster Cassandra ≥ 3 nœuds ou facturation cloud récurrente) |
| **Sécurité & chiffrement** | **++** (VPD, audit unifié, TDE/TLS déjà en place) | **+** (0 PII dans le catalogue vérifié ; TLS + ACL Redis + SCRAM MongoDB à activer en prod) | **+** (TLS/RBAC natifs depuis ES 8) | **+** (chiffrement OK, vigilance souveraineté UE / Cloud Act pour DynamoDB) |

---

## 4. Mesures

1. **Implémentation et requêtes vérifiées dans MongoDB (`L7_NoSQL/scripts/01_import_mongodb.py`, `03_index_mongodb.py`, `02_requetes_mongodb.py`, captures `6` à `8`, annexe L7)** :
   - Import dans `festival_l7.concerts` : **816 documents importés** (`count_documents({}) = 816`).
   - Indexation : 3 index créés (`id_scene_1`, `categorie_1`, `debut_1`) vérifiés via `list_indexes()` (capture `8-index-mongodb.png`).
   - Résultats vérifiés des 3 requêtes : scène 4 (`{"id_scene": 4}`) = **191 concerts** ; catégorie `jazz` (`{"categorie": "jazz"}`) = **145 concerts** ; tri chronologique (`sort("debut", 1).limit(5)`) = 5 premiers concerts dès le `2025-01-02 10:30:00`.
2. **Implémentation et structures vérifiées dans Redis (`L7_NoSQL/scripts/01_import_redis.py`, `02_requetes_redis.py`, captures `1` à `5.3`, annexe L7)** :
   - Chargement atomique par `pipeline(transaction=True)` : **816 `HASH`** (`concert:<id>`), **816 membres** dans `concerts:all` (`SCARD`) et **816 entrées** dans le `ZSET concerts:par_date` (`ZCARD`).
   - Résultats strictement cohérents avec MongoDB et Oracle : `SMEMBERS concerts:site:4` = **191 résultats** ; `SMEMBERS concerts:categorie:jazz` = **145 résultats** ; `ZRANGE concerts:par_date 0 4` = mêmes 5 premiers concerts chronologiques.
3. **Complémentarité avec les mesures Oracle (L5)** : sur Oracle, les requêtes d'analyse non optimisées sur `BILLET`/`CONCERT` consomment jusqu'à **2 142–2 156 blocs lus** (`L5_Performance_Securite/01_performance.sql`). Déporter les consultations catalogue hors d'Oracle isole les transactions `PKG_FORFAIT` (ADR-01).
4. **Limite mesurée en transparence (`L7_NoSQL/README.md` §4)** : aucun benchmark chiffré de latence en charge (temps de réponse p50/p95 en millisecondes sous concurrence) n'a été réalisé sur le kit mono-nœud local, et Cassandra, Elasticsearch et Neo4j ont été évalués par analyse comparative (`Comparaison_5_moteurs_NoSQL.md`) sans déploiement. Un tir de charge comparatif (ex. `k6` / `redis-benchmark`) devra valider les gains réels avant la mise en production.

---

## 5. Décision

Nous choisissons **l'option B (MongoDB pour le catalogue documentaire indexé + Redis pour le cache et les index mémoire `HASH`/`SET`/`ZSET`)** parce qu'elle réutilise MongoDB déjà présent pour le sharding (L6), découple entièrement les consultations catalogue de la billetterie Oracle au pic du 18/03/2026 et évite la lourdeur d'un cluster Elasticsearch ou Cassandra sur un catalogue structuré de 816 concerts.

---

## 6. Conséquences et risques

- **Ce qui devient facile** : servir instantanément les filtres par scène (`191` concerts sur Est), par catégorie (`145` en jazz) et le fil chronologique (`ZRANGE`) sans solliciter Oracle ; faire évoluer le document `concert` dans MongoDB (ajout d'artistes `JOUER`, liens médias, tags) sans migration de schéma ; préparer une extension naturelle de Redis aux compteurs temps réel ou sessions au pic.
- **Ce qui devient difficile** : maintenir la synchronisation entre **trois copies du catalogue** (Oracle source de vérité, MongoDB, Redis). Une modification de prix unitaire, d'horaire ou une annulation de concert dans Oracle n'est pas propagée automatiquement par les scripts d'import batch L7. De plus, `02_requetes_redis.py` effectue une boucle `HGETALL` par identifiant (pattern **N+1** : 191 allers-retours réseau pour la scène 4).
- **Risque 1 : dérive des données catalogue entre Oracle, MongoDB et Redis.** *Parade* : publier chaque mise à jour de `CONCERT` via un mécanisme événementiel (CDC / *outbox* depuis Oracle) qui met à jour MongoDB et invalide/rafraîchit les clés Redis (`DEL`/`HSET`) assorties d'un TTL court.
- **Risque 2 : surcoût réseau N+1 dans Redis et absence de persistance configurée.** *Parade* : regrouper les `HGETALL` dans un `pipeline()` côté client (1 seul aller-retour réseau au lieu de 191) ; en production, activer AOF/RDB ou traiter Redis comme un cache reconstructible depuis MongoDB/Oracle.
- **Risque 3 : piège TTL MongoDB identifié dans le script d'import.** Dans `01_import_mongodb.py`, le champ `debut` est stocké en chaîne de caractères (`"2025-01-02 10:30:00"`) et non en type BSON `Date` : un index TTL posé sur ce champ n'expirerait jamais. *Parade* : convertir `debut` en objet `datetime` Python (type BSON `Date`) avant d'activer tout index TTL.
- **Seuils de révision** :
  - *Simplification* : si le catalogue reste sous **10 000 concerts** (816 aujourd'hui) et que le trafic de consultation au pic reste sous **500 requêtes/seconde**, un simple cache applicatif/HTTP devant Oracle suffira et nous reviendrons à **l'option A** pour supprimer la tri-duplication.
  - *Spécialisation recherche* : si le besoin métier évolue vers la **recherche plein texte tolérante aux fautes** (biographies d'artistes, descriptions libres, facettes dynamiques au-delà de **50 000 fiches**), nous remplacerons le frontal de recherche par **l'option C (Elasticsearch)** ; si un besoin de **recommandation par graphe** (spectateurs × artistes × genres) émerge, un moteur graphe (**Neo4j**) viendra en complément sur compteurs agrégés.

---

## 7. Volet RGPD

- **Données personnelles concernées** : **aucune donnée personnelle de spectateur** n'est stockée dans MongoDB (`festival_l7.concerts`) ni dans Redis (`concert:*`, `concerts:site:*`, `concerts:categorie:*`, `concerts:par_date`). Les 8 champs importés depuis `concerts.csv` (`id_concert`, `libelle`, `categorie`, `id_scene`, `debut`, `duree_minutes`, `capacite`, `prix_unitaire`) sont des données de programmation publiques — respect maximal du principe de minimisation dès la conception (*privacy by design*). En revanche, toute extension future vers des fiches nominatives d'artistes (`PERSONNE`/`ARTISTE`) ou des sessions spectateurs Redis fera basculer ces clés dans le périmètre RGPD.
- **Minimisation (qui voit quoi)** : accès en lecture seule pour le site public ; comptes d'administration séparés pour l'ingestion (`01_import_*.py`). En production, cloisonnement des espaces de clés par **ACL Redis 7** (`~concert:*` en lecture seule pour le front-end, distinct d'un éventuel préfixe `~session:*`) et rôles RBAC MongoDB limités à la base `festival_l7`.
- **Durée de conservation et mécanisme** : conservation des concerts archivés **1 an** après la date `debut` dans MongoDB, automatisée par un **index TTL** après conversion de `debut` en type BSON `Date` (`expireAfterSeconds: 31536000`). Côté Redis, expiration systématique par `EXPIRE` (**24 h** sur le cache catalogue, reconstruit à la demande ; **30 min** sur d'éventuelles sessions futures, sans conservation persistante).
- **Droit à l'effacement (copies, répliques, caches et sauvegardes compris)** : en cas de retrait d'un concert ou d'effacement d'une donnée personnelle d'artiste/session future, la purge exécute séquentiellement : (1) suppression/anonymisation dans Oracle (source de vérité), (2) `deleteOne` dans MongoDB avec `writeConcern: "majority"` (propagé aux membres secondaires et aux index `id_scene`, `categorie`, `debut`), (3) `DEL concert:<id>` + `SREM` (`concerts:site:*`, `concerts:categorie:*`, `concerts:all`) + `ZREM concerts:par_date` dans Redis (propagé aux réplicas, suivi de la réécriture AOF/RDB `BGREWRITEAOF`), et (4) purge des sauvegardes/snapshots sous **30 jours** maximum.
- **Localisation et transferts** : instances MongoDB et Redis auto-hébergées dans l'Union européenne (aucun transfert hors UE). Le kit TP (`localhost:27022` et `localhost:6379`) fonctionnant sans authentification ni TLS, la mise en production impose : authentification SCRAM-SHA-256 (MongoDB) et ACL/mot de passe fort (Redis), **chiffrement TLS en transit** sur tous les flux applicatifs et inter-nœuds, et chiffrement disque au repos.

---

## 8. Liens

- `L7_NoSQL/README.md`, `L7_NoSQL/Comparaison_5_moteurs_NoSQL.md`, `L7_NoSQL/concerts.csv`
- `L7_NoSQL/scripts/01_import_mongodb.py`, `02_requetes_mongodb.py`, `03_index_mongodb.py`
- `L7_NoSQL/scripts/01_import_redis.py`, `02_requetes_redis.py`, `L7_NoSQL/preuves/captures/` (`1` à `8`)
- `L2_Chargement/M1.2_03_Controle.sql` (`C4`, `Q10`), `L5_Performance_Securite/01_performance.sql`, `ADR-01`, `ADR-02`
