# ADR-02 · Répartir les données par site : les spectateurs selon leur scène de rattachement, les billets selon la scène du concert

**Statut :** accepté le 11/12/2026 (L6 : fragmentation Oracle et sharding MongoDB).

**Contrainte imposée :** aucune contrainte particulière n'a été communiquée au groupe 04. Nous retenons celle du sujet (fragmenter les données par site, L6) complétée par une règle de localisation que nous nous fixons : **les données personnelles d'un spectateur sont stockées sur le site auquel il est rattaché**. Cette règle écarte la clé hachée (option C), qui disperse les spectateurs d'un site sur tous les shards, et justifie les zones MongoDB par site.

## 1. Contexte

Un siège sans concert et trois scènes : il faut décider où vit chaque donnée, pour que chaque site travaille en local et que le siège garde une vue globale. Les volumes sont déséquilibrés. Nord : 375 concerts, 173 355 billets, 9 993 spectateurs (45,7 %) · Sud : 250, 117 215, 7 023 (32,1 %) · Est : 191, 93 972, 4 856 (22,2 %). **13 016 personnes ont des opérations sur au moins deux sites (C6)**, mais seules **24 053 opérations valides sur 384 589 (6,3 %)** portent sur un concert d'une autre scène que celle du spectateur.

## 2. Options envisagées

- **A. Tout centraliser au siège** : un seul schéma `FESTIVAL`, accédé à distance par les sites.
- **B. Fragmentation par site** : CONCERT et SPECTATEUR par `id_scene`, BILLET suit son concert (fragmentation dérivée), un schéma par site, des liens et des vues globales au siège ; MongoDB shardé sur **`{SITE: 1, ID_PERSONNE: 1}`**, une zone par site.
- **C. Clé hachée `{ID_PERSONNE: "hashed"}`** : répartition uniforme sur les trois shards, sans lien avec le site.
- **D. Billets répartis selon le site de l'acheteur**, et non selon celui du concert.

## 3. Critères

| Critère | A · centralisé | B · par site + zones | C · clé hachée | D · billet suit le spectateur |
|---|---|---|---|---|
| Cohérence | ++ (une base ACID) | + (fragments disjoints, réplique statique) | + | − (jauge lue sur 3 fragments) |
| Disponibilité | −− (siège = point unique de panne) | + (panne Nord limitée à Nord, mesurée) | + | + |
| Latence | − (tout passe par le réseau) | ++ (93,7 % d'opérations locales) | − (requête par site sur 3 shards) | − pour les ventes d'un concert |
| Équilibre | + | − (Nord : 45,7 %) | ++ (≈ 33 % par shard) | − |
| Coût | ++ | − (4 schémas, 4 liens, 3 shards) | − (3 shards) | − |
| Sécurité | + (VPD de L5) | ++ (chaque site ne détient que ses lignes) | − (données d'un site dispersées) | + |

## 4. Mesures

- **Fragmentation Oracle** (logs 02 et 03 de L6) : 816 concerts, 384 542 billets et 21 872 spectateurs, dans les fragments comme dans les vues globales.
- **Sharding MongoDB** (`05_sharding_mongodb.txt`, captures 14 et 28) : 9 993, 7 023 et 4 856 documents possédés par shard1-rs, shard2-rs et shard3-rs. Juste après la migration, `$shardedDataDistribution` compte **11 879 documents orphelins** sur shard1-rs, supprimés après le délai de nettoyage (0 orphelin au contrôle final). Avec `explain()`, `find({SITE, ID_PERSONNE})` est routé **SINGLE_SHARD**, alors que `find({ID_PERSONNE})` sans SITE donne **SHARD_MERGE** (les 3 shards).
- **Panne et reprise** : NORD_USER verrouillé renvoie **ORA-28000** ; la bascule sur `CONCERT_NORD_REPLIQUE` relit les 375 concerts.
- **Opérations inter-sites** (calcul sur `operations_a_plat.csv`) : 6,3 %. Avec l'option D, le contrôle de jauge d'un concert lirait d'autres fragments pour ces billets.

## 5. Décision

Nous choisissons **B** : 93,7 % des opérations restent sur le site de leur concert, une panne ne touche qu'un site, et la clé `{SITE, ID_PERSONNE}` garde chaque spectateur sur le shard de sa zone. L'option C équilibrerait mieux les shards, mais elle disperserait les données de chaque site.

## 6. Conséquences et risques

- **Ce qui devient facile** : les requêtes filtrées par site visent un seul shard ou un seul fragment. Le contrôle de jauge d'un concert reste local (ADR-01).
- **Ce qui devient difficile** : les statistiques globales passent par les vues `UNION ALL` et les liens. Le masquage de L5 sur SPECTATEUR interdit la copie CTAS des fragments (**ORA-28081** à la relance) : les comptes de site doivent être exemptés (`EXEMPT REDACTION POLICY`), ce qui leur donne les coordonnées en clair de leurs seuls spectateurs.
- **Risque : un déséquilibre de charge**, puisque le shard Nord porte 45,7 % des documents. Parade : ajouter un shard à la zone Nord si besoin. Le préfixe `SITE` le permet sans changer de clé.
- **Risque : une réplique de secours obsolète.** `CONCERT_NORD_REPLIQUE` est une copie CTAS statique. Parade : la remplacer par une vue matérialisée rafraîchie, ou par une réplication continue en production.
- **Seuil de révision :** si la part d'opérations inter-sites dépasse **30 %** (6,3 % aujourd'hui), ou si un shard dépasse **60 %** des documents (45,7 % aujourd'hui), nous reprendrons l'option C pour MongoDB, ou l'option A pour Oracle.

## 7. Volet RGPD

- **Données personnelles concernées** : e-mail, téléphone, date d'inscription et scène dans les fragments SPECTATEUR ; nom et prénom restent dans PERSONNE, au siège. MongoDB ne contient que `ID_PERSONNE`, `DATE_INSCRIPTION`, `ID_SCENE` et `SITE` (ni nom, ni e-mail, ni téléphone).
- **Minimisation (qui voit quoi)** : chaque site ne voit que son fragment, `CENTRAL_USER` les vues globales, les analystes la vue sans données personnelles de L5.
- **Durée de conservation** : un spectateur sans billet depuis **3 ans** (durée de référence de la CNIL pour les données de prospection, à compter du dernier contact) est supprimé par une purge planifiée, dans la base source puis dans chaque fragment.
- **Effacement** : dans `FESTIVAL`, puis dans le fragment du site (les copies CTAS ne propagent rien), puis dans MongoDB par `deleteOne({SITE, ID_PERSONNE})`, routé sur un seul shard et propagé au replica set. Un document migré reste en orphelin sur l'ancien shard jusqu'au nettoyage (11 879 mesurés) : l'effacement n'est complet qu'après. Sauvegardes : à leur rotation, délai inscrit au registre.
- **Localisation et transferts** : schéma et shard du site, dans l'Union européenne ; liens chiffrés, aucun transfert hors UE.

## 8. Liens

L6 (scripts 02 à 05, logs, `L6_Justification_Sharding_CAP_PACELC.docx`), L5 (VPD, vue de restriction), C6, Q5, ADR-01.
