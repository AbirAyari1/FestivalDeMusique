# ADR-02 · Répartir les données par site : les spectateurs selon leur scène de rattachement, les billets selon la scène du concert

**Statut :** accepté le 11/12/2026 (L6 : fragmentation Oracle et sharding MongoDB).

> ⚠️ **À compléter par l'équipe : la contrainte imposée du groupe 04.** Indiquez-la ici, avec son effet sur le choix de la clé de répartition. Si elle porte sur la localisation des données personnelles, elle justifie directement l'option B face à l'option C.

## 1. Contexte

Le festival compte un siège sans concert et trois scènes. Il faut décider où vit chaque donnée, pour que chaque site travaille sur ses données locales et que le siège garde une vue globale. Les volumes mesurés sont déséquilibrés :

| Site | Concerts | Billets (dédoublonnés) | Spectateurs rattachés |
|---|---|---|---|
| Nord (id_scene 2) | 375 | 173 355 | 9 993 (45,7 %) |
| Sud (id_scene 3) | 250 | 117 215 | 7 023 (32,1 %) |
| Est (id_scene 4) | 191 | 93 972 | 4 856 (22,2 %) |

Les spectateurs circulent d'un site à l'autre : **13 016 personnes ont des opérations valides sur au moins deux sites (C6)**, et **3 766 ont un billet confirmé sur chacun des trois sites (Q5)**. Pourtant, seules **24 053 opérations valides sur 384 589 (6,3 %)** portent sur un concert d'une autre scène que celle du spectateur.

## 2. Options envisagées

- **A. Tout centraliser au siège** : un seul schéma `FESTIVAL`, sans fragmentation. Les sites y accèdent à distance.
- **B. Fragmentation horizontale par site** : CONCERT et SPECTATEUR sont répartis par `id_scene`, et BILLET suit son concert (fragmentation dérivée), dans les schémas NORD_USER, SUD_USER et EST_USER, avec des liens et des vues globales `UNION ALL` au siège. Côté MongoDB, la collection `spectateurs` est shardée sur **`{SITE: 1, ID_PERSONNE: 1}`** avec une zone par site.
- **C. Sharding MongoDB sur une clé hachée `{ID_PERSONNE: "hashed"}`** : la répartition est uniforme sur les trois shards, sans lien avec le site.
- **D. Fragmentation dérivée par spectateur** : chaque billet suit le site de rattachement de son acheteur, et non celui du concert.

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

- **Fragmentation Oracle** (`L6_Distribution/preuves/logs/02_fragmentation_oracle.txt`) : 375 + 250 + 191 = 816 concerts, 384 542 billets et 21 872 spectateurs. La somme des fragments égale la base source, et les vues globales en relisent autant (`03_liens_vues_oracle.txt`).
- **Sharding MongoDB** (`05_sharding_mongodb.txt`, captures 14 et 28) : 9 993, 7 023 et 4 856 documents possédés par shard1-rs, shard2-rs et shard3-rs. Juste après la migration, `$shardedDataDistribution` compte **11 879 documents orphelins** sur shard1-rs, supprimés après le délai de nettoyage (0 orphelin au contrôle final). Avec `explain()`, `find({SITE, ID_PERSONNE})` est routé **SINGLE_SHARD**, alors que `find({ID_PERSONNE})` sans SITE donne **SHARD_MERGE** (les 3 shards).
- **Panne et reprise** (`04_panne_reprise_oracle.txt`) : NORD_USER verrouillé renvoie **ORA-28000**. La bascule sur `CONCERT_NORD_REPLIQUE` relit les 375 concerts, puis le retour à la normale se fait après déverrouillage.
- **Opérations inter-sites** (calcul sur `L3_Normalisation/operations_a_plat.csv`) : 6,3 % des opérations valides ont un concert sur une autre scène que celle du spectateur. Avec l'option D, le contrôle de jauge d'un concert devrait lire les billets d'autres fragments pour ces opérations.

## 5. Décision

Nous choisissons **B** : 93,7 % des opérations restent sur le site de leur concert, une panne ne touche qu'un site, et la clé `{SITE, ID_PERSONNE}` garde chaque spectateur sur le shard de sa zone. L'option C équilibrerait mieux les shards, mais elle disperserait les données de chaque site.

## 6. Conséquences et risques

- **Ce qui devient facile** : les requêtes filtrées par site visent un seul shard ou un seul fragment. Le contrôle de jauge d'un concert reste local (ADR-01).
- **Ce qui devient difficile** : les statistiques globales passent par les vues `UNION ALL` et les liens. Le masquage de L5 sur SPECTATEUR interdit la copie CTAS des fragments (**ORA-28081** à la relance) : les comptes de site doivent être exemptés (`EXEMPT REDACTION POLICY`), ce qui leur donne les coordonnées en clair de leurs seuls spectateurs. Le parcours d'un spectateur sur plusieurs sites (13 016 personnes) demande de lire plusieurs fragments.
- **Risque : un déséquilibre de charge**, puisque le shard Nord porte 45,7 % des documents. Parade : ajouter un shard à la zone Nord si besoin. Le préfixe `SITE` le permet sans changer de clé.
- **Risque : une réplique de secours obsolète.** `CONCERT_NORD_REPLIQUE` est une copie CTAS statique. Parade : la remplacer par une vue matérialisée rafraîchie, ou par une réplication continue en production.
- **Risque : une panne d'un site entier.** Ses concerts restent lisibles par la réplique, mais ses ventes s'arrêtent. C'est accepté.
- **Seuil de révision :** si la part d'opérations inter-sites dépasse **30 %** (6,3 % aujourd'hui), ou si un shard dépasse **60 %** des documents (45,7 % aujourd'hui), nous reprendrons l'option C pour MongoDB, ou l'option A pour Oracle.

## 7. Volet RGPD

- **Données personnelles concernées** : dans les fragments SPECTATEUR, l'e-mail, le téléphone, la date d'inscription et la scène. Le nom et le prénom restent dans PERSONNE, au siège. La collection MongoDB ne contient que `ID_PERSONNE`, `DATE_INSCRIPTION`, `ID_SCENE` et `SITE` : ni nom, ni e-mail, ni téléphone (minimisation vérifiée sur l'en-tête de `spectateurs_festival.csv`).
- **Minimisation (qui voit quoi)** : chaque compte de site ne voit que son fragment. Au siège, `CENTRAL_USER` voit les vues globales. Les analystes passent par la vue sans données personnelles de L5.
- **Durée de conservation** : un spectateur sans billet depuis **3 ans** (durée de référence de la CNIL pour les données de prospection, à compter du dernier contact) est supprimé par une purge planifiée, appliquée dans la base source puis dans chaque fragment.
- **Effacement** : une demande d'effacement se traite dans `FESTIVAL`, puis dans le fragment du site (`DELETE` par l'identifiant), puis dans MongoDB par un `deleteOne({SITE, ID_PERSONNE})`. Ce dernier, routé sur un seul shard grâce à la clé, est propagé aux membres du replica set. Tant que le nettoyage n'a pas eu lieu, un document migré existe encore en orphelin sur l'ancien shard (11 879 mesurés) : l'effacement n'est complet qu'après ce délai. Les fragments étant des copies CTAS, rien n'est propagé automatiquement : chaque copie doit être traitée. Dans les sauvegardes, la donnée disparaît à leur rotation, avec un délai à inscrire au registre.
- **Localisation et transferts** : les données d'un site sont stockées dans le schéma et le shard de ce site, dans l'Union européenne. Les liens entre le siège et les sites transitent chiffrés, sans transfert hors UE.

## 8. Liens

L6 (scripts 02 à 05, logs, `L6_Justification_Sharding_CAP_PACELC.docx`), L5 (VPD, vue de restriction), C6, Q5, ADR-01.
