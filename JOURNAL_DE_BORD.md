# Journal de bord — Groupe 04 · Festival de musique sur trois scènes

> **Ébauche à compléter par l'équipe.** Les dates, les auteurs et les décisions ci-dessous sont repris de l'historique Git et des commentaires des scripts : ils sont vérifiables. Les champs **[à compléter]** demandent ce que seuls les membres savent : les impasses, et le **message d'erreur exact** de chaque problème rencontré avec sa résolution. Le sujet l'exige : « décisions, impasses, erreurs rencontrées (message exact) et leur résolution ».

| Date | Qui | Livrable | Ce qui a été fait / décidé | Erreur rencontrée (message exact) | Résolution |
|---|---|---|---|---|---|
| 26/10/2026 | Abir | — | Création du dépôt GitHub. | | |
| 29/10/2026 | Abir | L1, L2 | Premier script de création des tables. Scripts de staging, de chargement et de contrôle, et jeu de données d'artistes. | [à compléter] | [à compléter] |
| 29/10/2026 | Abir | L2 | **Décision** : importer les CSV dans des tables `STG_*` entièrement en texte, pour qu'aucune valeur défectueuse ne bloque l'import. La conversion passe ensuite par `f_int`, `f_num` et `f_date`, qui renvoient NULL. | [à compléter] | |
| 01/11/2026 | Maria | L4 | Package `PKG_FORFAIT`, triggers (audit, date, transition), démonstration de concurrence en deux sessions. **Décision** : `SELECT … FOR UPDATE` sur CONCERT, dans l'ordre croissant des identifiants, pour éviter l'interblocage (ADR-01). | [à compléter] | |
| 06/12/2026 | Manel | L1 | MCD, règles de gestion, MLD et mise à jour du script de création. **Décision** : la table RATTACHER est retirée du modèle (voir le correctif L4 recalé). | | |
| 06/12/2026 | Manel | L2 | Défauts trouvés dans les CSV : nom de scène « Site Scène Nord » refusé par `CK_SCENE_NOM`, rôle en minuscules refusé par `CK_SCENE_ROLE` (corrigés) ; 90 doublons de personnes fusionnés (813 billets réaffectés) ; 400 billets sur un concert inexistant, 96 datés après le concert et 64 de montant négatif (rejetés) ; 47 doublons d'opérations. | Message ORA exact du refus de contrainte : [à compléter] | Tables STG + table ANOMALIE |
| 06/12/2026 | Manel | L2 | Valeurs de contrôle C1 à C9, vérifiées par un second calcul fait directement sur les CSV. **Décision** : les 47 doublons sont écartés de BILLET mais comptés dans C1 à C9, comme le veut la définition du sujet. | [à compléter si un écart a été trouvé entre les deux calculs] | |
| 06/12/2026 | Manel | L3 | Fichier des opérations à plat (script Python), dépendances fonctionnelles, décomposition en 3NF et deux dénormalisations. | | |
| 06/12/2026 | Abir | — | Déclaration d'usage de l'IA dans le README. Fusion de la PR n° 1 (branche L2). | | |
| 06/12/2026 | Maria | L4 | L4 recalé sur `main` : références à RATTACHER supprimées, `SEQ_BILLET` démarrée au-dessus du plus grand `id_billet` chargé, démonstration rendue relançable. | **ORA-00942** sur `v$session` à l'étape A6 (d'après le commentaire du script) | `GRANT SELECT ON v_$session TO festival;` en SYSTEM |
| 07/12/2026 | Maria | L5 | Index (R1 à R3), vue matérialisée `MV_CA_SITE_CATEGORIE`, rôles, VPD, masquage et audit unifié. **Décision** : index couvrant `(date_billet, montant)` plutôt que `date_billet` seul. | `DBMS_XPLAN.DISPLAY_CURSOR` affiche le plan du dernier appel DBMS_OUTPUT et non celui de la requête (d'après le commentaire du script) : [message exact] | `SET SERVEROUTPUT OFF` avant les plans |
| 07/12/2026 | Maria | L5 | Preuve de l'audit unifié. **Impasse** : le filtre sur la colonne `unified_audit_policies` ne montrait pas les lectures réussies (colonne non remplie pour elles), d'après le commentaire de `04_preuves.sql`. | Aucune ligne renvoyée | Filtre sur l'objet et les comptes à la place |
| 11/12/2026 | Mohamed Aziz | L6 | Mesures par site, fragmentation par CTAS, liens, vues globales, panne et reprise du site Nord, sharding MongoDB `{SITE, ID_PERSONNE}` avec zones (ADR-02). | Initialisation du cluster : `NativeCommandError` dans le log `01_initialisation_cluster.txt`, puis « deja initialise » | [à compléter] |
| 11/12/2026 | Mohamed Aziz | L6 | Panne simulée : `ALTER USER nord_user ACCOUNT LOCK`. | **ORA-28000 : account is locked** (attendu) | Bascule sur `CONCERT_NORD_REPLIQUE`, puis déverrouillage |
| 11/12/2026 | Mohamed Aziz | L7 | MongoDB (catalogue des concerts, 816 documents, 3 index) et Redis (HASH, SET, ZSET). Comparaison des 5 moteurs. | [à compléter] | |
| 11/12/2026 | Équipe | L8 | ADR-01 (forfait tout ou rien) et ADR-02 (répartition par site). | | |

## Impasses (pistes abandonnées)

- [à compléter : par exemple une première version du modèle avec RATTACHER, et pourquoi elle a été abandonnée]
- [à compléter]
