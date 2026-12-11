\# L7 — Comparaison des cinq moteurs NoSQL



\## 1. Objectif



Cette comparaison évalue cinq moteurs NoSQL selon les besoins de la plateforme de gestion d'un festival de musique : MongoDB, Redis, Cassandra, Elasticsearch et Neo4j.



Les critères retenus sont le modèle de données, la distribution, la réplication, la cohérence (CAP/PACELC), les cas d'utilisation, l'architecture, les requêtes, les index et performances, ainsi que la conservation et la suppression des données (RGPD).



\## 2. Grille comparative



| Critère | MongoDB | Redis | Cassandra | Elasticsearch | Neo4j |

|---|---|---|---|---|---|

| Modèle de données | Documents BSON | Clé-valeur et structures de données | Colonnes larges | Documents JSON indexés pour la recherche | Graphe : nœuds et relations |

| Distribution / partitionnement | Sharding horizontal | Redis Cluster et partitionnement par slots | Partitionnement automatique par clés | Sharding par index et shards | Cluster avec répartition et réplication selon l'architecture |

| Réplication | Replica sets avec élection d'un primaire | Réplication primaire-réplicas, généralement asynchrone | Réplication multi-nœuds | Réplicas de shards | Réplication et mécanismes de cluster |

| CAP / PACELC | CP dans le modèle de replica set avec écritures majoritaires ; compromis cohérence/disponibilité | Dépend du mode : instance standalone sans tolérance aux partitions ; Redis Cluster privilégie la disponibilité de certains accès, avec réplication asynchrone | AP par défaut avec cohérence réglable selon le niveau de lecture et d'écriture | Modèle distribué avec disponibilité et cohérence à analyser selon les opérations ; recherche near-real-time | Généralement orienté cohérence dans un cluster causal ; compromis selon la configuration |

| Cas d'utilisation pour le festival | Catalogue des concerts, scènes et artistes | Cache, sessions, compteurs et accès rapides | Historique des événements, journaux et données volumineuses | Recherche textuelle dans les concerts et descriptions | Relations artistes-scènes, collaborations et recommandations |

| Architecture | Base orientée documents | Stockage en mémoire avec persistance configurable | Architecture distribuée peer-to-peer | Moteur distribué basé sur des index inversés | Base orientée graphes |

| Requêtes | Recherche documentaire, filtres et agrégations | Commandes directes sur les clés, HASH, SET et ZSET | CQL, requêtes orientées clés de partition | API Query DSL et recherche full-text | Cypher, parcours de relations |

| Index et performances | Index simples, composés et géospatiaux ; bonnes performances sur les recherches ciblées | Accès très rapide en mémoire ; performances dépendantes des structures et des commandes | Performant pour les requêtes prévues par le modèle et les clés de partition | Optimisé pour la recherche textuelle et les agrégations | Optimisé pour les parcours de relations |

| Conservation / RGPD | Suppression de documents, politiques TTL et gestion des données personnelles | Expiration TTL et suppression par clé | Suppression et TTL ; attention aux mécanismes de tombstones et à la compaction | Suppression de documents et gestion du cycle de vie des index | Suppression des nœuds et relations, avec gestion des dépendances |



\## 3. Analyse des moteurs retenus



\### 3.1 MongoDB



MongoDB est utilisé pour stocker le catalogue des concerts sous forme de documents. Chaque document contient les informations d'un concert : identifiant, libellé, catégorie, scène, date, durée, capacité et prix.



\*\*Implémentation réalisée :\*\*

\- Import de 816 concerts dans la collection `festival\_l7.concerts`.

\- Création de trois index sur `id\_scene`, `categorie` et `debut`.

\- Trois requêtes : concerts d'une scène, concerts d'une catégorie et classement chronologique.



MongoDB est adapté à ce besoin grâce à son modèle documentaire flexible et à ses capacités de filtrage et d'agrégation.



\### 3.2 Redis



Redis est utilisé pour fournir un accès rapide aux informations des concerts grâce à des structures de données adaptées aux différents besoins.



\*\*Implémentation réalisée :\*\*

\- Import de 816 concerts.

\- Utilisation de HASH pour stocker les informations de chaque concert.

\- Utilisation de SET pour indexer les concerts par scène et par catégorie.

\- Utilisation de ZSET pour classer les concerts par date.

\- Trois requêtes : concerts d'une scène, concerts d'une catégorie et cinq premiers concerts chronologiques.



Redis est particulièrement adapté aux accès rapides et aux données fréquemment consultées. Dans notre réalisation, il fonctionne en mode

