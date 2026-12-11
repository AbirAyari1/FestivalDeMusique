# Journal de bord — Groupe 04 · Festival de musique sur trois scènes

Les dates et les auteurs sont ceux de l'historique Git. Les décisions et les erreurs sont reprises des scripts, de leurs commentaires et des journaux d'exécution du dépôt. La dernière partie (11/12/2026) décrit la relance complète sur un kit neuf, faite avec l'assistant IA (voir `DECLARATION_IA.md`).

## Octobre – novembre 2026

| Date | Qui | Livrable | Décision, travail | Erreur rencontrée et résolution |
|---|---|---|---|---|
| 26/10 | Abir | — | Création du dépôt GitHub. | |
| 29/10 | Abir | L1, L2 | Premier script de création des tables ; scripts de staging, de chargement, de contrôle, jeu de données d'artistes. **Décision** : importer les CSV dans des tables `STG_*` entièrement en texte, puis convertir avec `f_int`, `f_num` et `f_date`, qui renvoient NULL au lieu d'échouer. Aucune valeur défectueuse ne bloque ainsi l'import. | |
| 01/11 | Maria | L4 | Package `PKG_FORFAIT`, triggers (audit, date, transition), démonstration de concurrence en deux sessions. **Décision** : `SELECT … FOR UPDATE` sur la ligne CONCERT, dans l'ordre croissant des identifiants, pour éviter l'interblocage (ADR-01). | |

## Décembre 2026

| Date | Qui | Livrable | Décision, travail | Erreur rencontrée et résolution |
|---|---|---|---|---|
| 06/12 | Manel | L1 | MCD, règles de gestion, MLD, mise à jour du script de création. **Décision** : la table RATTACHER est retirée du modèle ; le rattachement (scène, date d'inscription) est porté par SPECTATEUR. | |
| 06/12 | Manel | L2 | Défauts des CSV : nom « Site Scène Nord » et rôle en minuscules (refusés par `CK_SCENE_NOM` et `CK_SCENE_ROLE`, corrigés) ; 90 doublons de personnes fusionnés (813 billets réaffectés) ; 400 billets sur un concert inexistant, 96 datés après le concert et 64 de montant négatif (rejetés et tracés dans ANOMALIE) ; 47 doublons d'opérations. | Contraintes qui refusent les lignes → table ANOMALIE (CORRIGEE, FUSIONNEE, REJETEE). |
| 06/12 | Manel | L2 | Valeurs C1 à C9, vérifiées par un second calcul fait directement sur les CSV. **Décision** : les 47 doublons sont écartés de BILLET mais comptés dans C1 à C9, comme le veut la définition du sujet. | |
| 06/12 | Manel | L3 | Fichier des opérations à plat (Python), dépendances fonctionnelles, 3NF, dénormalisations. | |
| 06/12 | Abir | — | Déclaration d'usage de l'IA (première version), fusion de la PR n° 1. | |
| 06/12 | Maria | L4 | L4 recalé sur `main` : références à RATTACHER supprimées, `SEQ_BILLET` démarrée au-dessus du plus grand `id_billet`, démonstration relançable. | **ORA-00942** sur `v$session` à l'étape A6 → `GRANT SELECT ON v_$session TO festival` en SYSTEM. |
| 07/12 | Maria | L5 | Index R1 à R3, vue matérialisée, rôles, VPD, masquage, audit unifié. **Décision** : index couvrant `(date_billet, montant)` plutôt que `date_billet` seul. | `DISPLAY_CURSOR` affichait le plan du dernier appel DBMS_OUTPUT → `SERVEROUTPUT OFF` avant les plans. **Impasse** : filtrer l'audit sur `unified_audit_policies` ne montrait pas les lectures réussies → filtre sur l'objet et les comptes. |
| 11/12 | Mohamed Aziz | L6 | Mesures par site, fragmentation CTAS, liens, vues globales, panne et reprise de Nord, sharding MongoDB `{SITE, ID_PERSONNE}` avec zones (ADR-02). | Panne simulée : **ORA-28000 : account is locked** (attendu) → bascule sur `CONCERT_NORD_REPLIQUE`. |
| 11/12 | Mohamed Aziz | L7 | MongoDB (816 documents, 3 index) et Redis (HASH, SET, ZSET) ; comparaison des 5 moteurs. | |

## 11/12/2026 — relance complète sur un kit neuf (avec l'assistant IA)

Oracle AI Database 26ai Free 23.26.4 (PDB FREEPDB1), MongoDB 8.0, Redis 7. Les journaux sont dans les dossiers `preuves_relance_kit_neuf/`.

| Étape | Résultat | Erreur rencontrée et résolution |
|---|---|---|
| L1, L2 | 4 scènes, 21 872 personnes, 816 concerts et 384 542 billets chargés. **C1 à C9 identiques** au README. | Le README ne disait pas comment créer le schéma festival → ajout de `L1_Modele/00_creation_utilisateur.sql`. |
| L4 | **11 tests sur 11 OK.** Concurrence : sans verrou, 12 places vendues pour 10 ; avec verrou, B attend (`enq: TX - row lock contention`), puis reçoit ORA-20002. | |
| L5 | Blocs lus : R1 2 114 → 52, R2 2 114 → 1 317, R3 396 → 4, vue matérialisée 2 131 → 2. Preuves par compte conformes (consultant : ORA-00942 ; site_nord : 9 993 spectateurs masqués ; audit : codes 0 et 2004). | |
| L6 | Fragments, liens et vues : 816 / 384 542 / 21 872. Panne : ORA-28000 → bascule, 375 concerts. | Les comptes NORD_USER… n'étaient créés par aucun script → ajout de `00_creation_comptes.sql`. CTAS de SPECTATEUR refusé : **ORA-28081: Insufficient privileges. The command references a redacted object.** (le masquage de L5 bloque la copie) → `GRANT EXEMPT REDACTION POLICY` aux comptes de site. Aucun script ne donnait à DONNEES_USER le droit de lire `nord_user.concert` : sans lui, la copie de secours échoue (**ORA-00942: table or view "NORD_USER"."CONCERT" does not exist**, vérifié) → `GRANT` ajouté (partie A0 du script 04). Pas de fichier pour le cluster MongoDB → ajout de `docker/docker-compose.yml`. |
| L6 MongoDB | 21 872 documents importés ; répartition 9 993 / 7 023 / 4 856 ; `SINGLE_SHARD` avec SITE, `SHARD_MERGE` sans. | Juste après la migration : 11 879 documents orphelins sur shard1-rs (nettoyage différé de MongoDB). |
| L7 | MongoDB et Redis : 816 concerts importés, requêtes conformes au README de L7. | |
| Bonus | Types T_PERSONNE, T_SPECTATEUR et T_ARTISTE (héritage, méthodes redéfinies), table d'objets, 2 requêtes (polymorphisme, TREAT). Les dépenses retrouvent celles de Q3. | |
