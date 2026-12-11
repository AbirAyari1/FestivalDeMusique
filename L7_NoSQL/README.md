# L7 - NoSQL

Cette partie présente l'utilisation de deux moteurs NoSQL pour répondre aux besoins de la plateforme du festival : MongoDB et Redis.

## Contenu

- `scripts/` : scripts d'importation, de création d'index et de requêtes.
- `preuves/captures/` : captures des résultats d'exécution.
- `preuves/logs/` : résultats et traces d'exécution.
- `Comparaison_5_moteurs_NoSQL.md` : comparaison des cinq moteurs NoSQL.
- `concerts.csv` : données sources des concerts.

## 1. MongoDB

MongoDB est utilisé pour stocker le catalogue des concerts sous forme de documents.

### Importation

Le script `scripts/01_import_mongodb.py` importe les données de `concerts.csv` dans la base `festival_l7`, collection `concerts`.

Résultat : **816 documents importés**.

### Index

Le script `scripts/03_index_mongodb.py` crée trois index :

- `id_scene` : recherche par scène.
- `categorie` : recherche par catégorie.
- `debut` : tri chronologique.

### Requêtes réalisées

Le script `scripts/02_requetes_mongodb.py` exécute trois requêtes :

1. Recherche des concerts de la scène 4 : **191 résultats**.
2. Recherche des concerts de catégorie jazz : **145 résultats**.
3. Récupération des cinq concerts les plus anciens, triés par date.

## 2. Redis

Redis est utilisé pour fournir un accès rapide aux informations des concerts.

### Modélisation

- HASH : stockage des informations de chaque concert.
- SET : indexation des concerts par scène et par catégorie.
- ZSET : indexation chronologique des concerts.

### Importation

Le script `scripts/01_import_redis.py` importe les 816 concerts depuis `concerts.csv`.

Résultat : **816 concerts importés** et 816 entrées dans l'index chronologique.

### Requêtes réalisées

Le script `scripts/02_requetes_redis.py` exécute trois requêtes :

1. `SMEMBERS concerts:site:4` : récupération des concerts de la scène 4 (**191 résultats**).
2. `SMEMBERS concerts:categorie:jazz` : récupération des concerts de catégorie jazz (**145 résultats**).
3. `ZRANGE concerts:par_date 0 4` : récupération des cinq premiers concerts par date.

Les identifiants retournés permettent de récupérer les informations détaillées dans les HASH.

## 3. Comparaison

La comparaison détaillée de MongoDB, Redis, Cassandra, Elasticsearch et Neo4j est disponible dans `Comparaison_5_moteurs_NoSQL.md`.

## 4. Limites

MongoDB et Redis ont été installés, alimentés et interrogés dans le cadre de cette réalisation.

Cassandra, Elasticsearch et Neo4j sont étudiés dans la comparaison théorique, mais n'ont pas été déployés ni testés.

Aucun benchmark chiffré de performances n'a été réalisé.