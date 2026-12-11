PROJET DATA STORAGE SYSTEMS — FESTIVAL DE MUSIQUE SUR TROIS SCÈNES
Groupe 04 · SGBD : Oracle (SQL Developer)
=====================================================================

1. CONTENU
---------------------------------------------------------------------
  L1_Modele/
    regles_de_gestion.md       règles de gestion et contraintes associées
    mcd.png                    schéma entité-association
    schema_relationnel.md      schéma relationnel
    01_creation_tables.sql     création des tables du modèle
                               (PERSONNE, SPECTATEUR, ARTISTE, SCENE,
                               CONCERT, BILLET, JOUER)

  L2_Chargement/
    M1.2_01_Staging.sql        tables d'import STG_* (tout en texte)
    M1.2_02_Chargement.sql     chargement des CSV et traitement des défauts
    M1.2_03_Controle.sql       valeurs de contrôle C1 à C9 et 10 requêtes
                               métier, résultats en commentaire
    M1.2_04_jeu_de_donnees_extra.sql
                               jeu de données fictif pour ARTISTE et JOUER

  Données sources : scenes.csv, spectateurs.csv, concerts.csv,
  billets.csv (fichier donnees_groupe_04.zip fourni par l'enseignante).


2. ORDRE D'EXÉCUTION
---------------------------------------------------------------------
Chaque script s'exécute dans SQL Developer avec F5 (« Exécuter le script »),
dans un même schéma (nous avons utilisé un utilisateur dédié, festival,
sur la PDB FREEPDB1 du kit).

  1) L1_Modele/01_creation_tables.sql
  2) L2_Chargement/M1.2_01_Staging.sql
  3) Import des CSV : dans le panneau Connexions > Tables (actualiser),
     clic droit sur la table > Importer des données
       - encodage UTF-8, séparateur virgule, « En-tête » coché
       - méthode : Insérer
         scenes.csv      -> STG_SCENES
         spectateurs.csv -> STG_SPECTATEURS
         concerts.csv    -> STG_CONCERTS
         billets.csv     -> STG_BILLETS (385 149 lignes, quelques minutes)
  4) L2_Chargement/M1.2_02_Chargement.sql
  5) L2_Chargement/M1.2_03_Controle.sql
  6) L2_Chargement/M1.2_04_jeu_de_donnees_extra.sql (facultatif)

Suite (L3 à L7) :

  7) L3_Normalisation/creation_fichier_operations_a_plat.py
     (le résultat est déjà fourni dans operations_a_plat.zip)
  8) L4_Fiabilite/01_fiabilite.sql            connexion festival
     puis 02_session_A.sql et 03_session_B.sql dans deux sessions
     non partagées (Ctrl+Maj+N), en suivant les étapes A1/B1…
     Étape A6 : une fois, en SYSTEM :
       GRANT SELECT ON v_$session TO festival;
  9) L5_Performance_Securite/00_droits_system.sql   connexion SYSTEM
     L5_Performance_Securite/01_performance.sql     connexion festival
       (SERVEROUTPUT à OFF pour les plans)
     L5_Performance_Securite/02_securite_objets.sql connexion festival
     L5_Performance_Securite/03_securite_system.sql connexion SYSTEM
     L5_Performance_Securite/04_preuves.sql         un bloc par compte
       (consultant, site_nord, site_sud, site_est)
 10) L6_Distribution/scripts/ dans l'ordre 01 à 06, avec la connexion
     indiquée en tête de chaque étape (festival, NORD_USER, SUD_USER,
     EST_USER, CENTRAL_USER, DONNEES_USER). 05 est un script mongosh, à
     lancer sur le routeur mongos du cluster shardé, après l'import de
     L6_Distribution/spectateurs_festival.csv dans festival.spectateurs.
     ⚠ À compléter : le script de création des comptes NORD_USER,
     SUD_USER, EST_USER, CENTRAL_USER et DONNEES_USER, et le fichier
     docker compose du cluster MongoDB (absents du dépôt).
 11) L7_NoSQL/scripts/ (Python 3, paquets pymongo et redis), lancés
     depuis la racine du dépôt :
       01_import_mongodb.py, 03_index_mongodb.py, 02_requetes_mongodb.py
       (MongoDB sur localhost:27022)
       01_import_redis.py, 02_requetes_redis.py (Redis sur localhost:6379)
 12) L8_ADR/ : ADR-01 et ADR-02 (lecture seule)

Journal de bord : JOURNAL_DE_BORD.md · Déclaration IA : DECLARATION_IA.md

Tous les scripts sont ré-exécutables : 01 supprime les tables existantes,
02 et 04 vident d'abord les données qu'ils chargent. 02 vide aussi JOUER :
relancer 04 après chaque exécution de 02.


3. PRINCIPE DU CHARGEMENT
---------------------------------------------------------------------
  - Les CSV sont importés tels quels dans les tables STG_*, dont toutes
    les colonnes sont en texte : aucune valeur défectueuse ne bloque
    l'import.
  - M1.2_02_Chargement.sql convertit les valeurs avec des fonctions qui
    renvoient NULL au lieu de planter (f_int, f_num, f_date), détecte
    les défauts, puis insère seulement les lignes valides.
  - Chaque défaut est tracé dans la table ANOMALIE (table d'origine,
    identifiant, motif, traitement, détail). Traitements possibles :
      CORRIGEE   la ligne est chargée après correction
      FUSIONNEE  doublon de personne, ses billets sont réaffectés
      REJETEE    la ligne n'est pas chargée
  - Index créés sur les clés étrangères de BILLET et CONCERT (Oracle ne
    les crée pas automatiquement).


4. DÉFAUTS DÉTECTÉS ET TRAITEMENT
---------------------------------------------------------------------
scenes.csv
  - Nom « Site Scène Nord/Sud/Est » au lieu de « Scène Nord/Sud/Est »
    (refusé par CK_SCENE_NOM)                         -> CORRIGEE (3)
  - Rôle en minuscules « site », « siège »
    (refusé par CK_SCENE_ROLE)                        -> CORRIGEE (4)

spectateurs.csv
  - 90 personnes saisies deux fois : même e-mail une fois normalisé
    (minuscules, sans espaces), mêmes nom, prénom, téléphone, site.
    On garde le plus petit identifiant ; les 813 billets passés sous
    l'autre identifiant lui sont rattachés              -> FUSIONNEE (90)
  - 23 spectateurs sans e-mail : pas un défaut, chaque ligne reste une
    personne distincte.
  - La colonne ville n'est pas chargée : elle est toujours égale à la
    ville de la scène de rattachement (dépendance id_scene -> ville).

billets.csv
  - Ressource inexistante : id_concert absent de
    concerts.csv                                        -> REJETEE (400)
  - Date de l'opération après le début du concert       -> REJETEE (96)
  - Montant négatif (refusé par CK_BILLET_MONTANT)      -> REJETEE (64)
  - Opération enregistrée deux fois à l'identique (seul id_billet
    change), surtout pendant le pic de mise en vente.
    On garde le premier id_billet                       -> REJETEE (47)
    Ces 47 opérations sont écartées de BILLET, mais restent valides au
    sens de la définition du sujet : elles sont comptées dans C1 à C9.

Signalés mais conservés (pas des erreurs de saisie)
  - Concerts en sur-réservation de 1 à 3 places : impossible de savoir
    quelle opération retirer ; mesuré par C7.
  - Concerts qui se chevauchent sur une même scène : listés à la fin
    de M1.2_02_Chargement.sql.

Contrôlés sans défaut trouvé : identifiants non numériques, dates
impossibles, montant différent de places x prix, nombre de places hors
1..10, statut inconnu, usager inexistant, site de rattachement inconnu,
date d'inscription manquante.


5. HYPOTHÈSES ET CORRESPONDANCES
---------------------------------------------------------------------
  personne / usager      SPECTATEUR (sous-type de PERSONNE)
  opération              BILLET
  ressource              CONCERT
  site                   SCENE de rôle 'Site' (le siège n'est pas un site)
  site d'une opération   scène de son concert
  opération valide       définition du sujet : ressource existante,
                         montant positif ou nul, date antérieure ou égale
                         au début du concert (vue V_OPERATION_VALIDE,
                         créée par M1.2_03_Controle.sql)
  opération confirmée    statut CONFIRMEE dans le CSV -> 'PAYE'
                         (ANNULEE -> 'ANNULE')
  opération groupée      opérations ayant le même id_groupe dans le CSV.
                         Dans le modèle, l'association réflexive
                         BILLET.id_billet_groupe relie chaque billet du
                         groupe au plus petit id_billet valide du groupe.


6. VALEURS DE CONTRÔLE
---------------------------------------------------------------------
  C1  personnes distinctes                         21 872
  C2  opérations non valides                       560
        ressource inexistante 400 · date après le début 96
        montant négatif 64
  C3  opérations valides confirmées                354 970
  C4  jour le plus chargé                          2026-03-18 : 15 661
  C5  chiffre d'affaires par site                  Scène Nord 23 134 543,00
                                                   Scène Sud  15 765 930,00
                                                   Scène Est  12 376 730,00
  C6  personnes actives sur au moins deux sites    13 016
  C7  ressources en sur-réservation                30
  C8  opérations groupées sur au moins deux sites  1 908
  C9  places confirmées par catégorie              classique 193 740
                                                   électro   186 772
                                                   rock      172 946
                                                   rap       171 079
                                                   jazz      160 374

Si seules les opérations confirmées comptaient pour C6, C6 vaudrait
12 477.
Si les 47 opérations en double étaient écartées (comme dans BILLET) :
C2 607, C3 354 923, C4 15 659, C5 23 131 964 / 15 764 414 / 12 372 109,
C7 16, C9 193 724 / 186 708 / 172 909 / 171 065 / 160 350 ; C1, C6 et
C8 inchangés.


7. REQUÊTES MÉTIER (M1.2_03_Controle.sql)
---------------------------------------------------------------------
Les requêtes métier portent sur BILLET (données dédoublonnées).

  Q1   CA, concerts et billets par scène, siège compris   jointure externe
  Q2   spectateurs rattachés à chaque scène               jointure externe
  Q3   spectateurs ayant dépensé au moins 5 000 €         HAVING
  Q4   concert le mieux rempli de chaque catégorie        sous-requête corrélée
  Q5   spectateurs ayant un billet confirmé sur
       tous les sites (3 766)                             division
  Q6   3 meilleurs concerts par CA dans chaque site       fenêtrage (RANK)
  Q7   CA par trimestre et cumul                          fenêtrage (SUM OVER)
  Q8   taux de remplissage moyen par site et catégorie
  Q9   taux d'annulation par catégorie
  Q10  5 jours les plus chargés et part du total
       (pic de mise en vente)                             fenêtrage


8. DONNÉES ARTISTES (M1.2_04_jeu_de_donnees_extra.sql)
---------------------------------------------------------------------
Les CSV ne contiennent pas d'artistes. Le script ajoute un jeu de
données fictif :
  - 30 artistes, 6 par genre, identifiants 100001 à 100030 dans PERSONNE
    (pour ne pas croiser les spectateurs, identifiants 1 à 21 962)
  - 1 632 passages dans JOUER : 1 à 3 artistes du même genre par
    concert ; le dernier à passer est la tête d'affiche, au plus gros
    cachet.
5 artistes se retrouvent sur deux concerts qui se chevauchent : ce sont
les concerts déjà en chevauchement dans concerts.csv.


9. VÉRIFICATION DES RÉSULTATS
---------------------------------------------------------------------
L'ensemble des scripts a été exécuté dans l'ordre ci-dessus sur une
installation neuve du kit du cours (Oracle AI Database 26ai Free, PDB
FREEPDB1), sans erreur, puis ré-exécuté sur la base déjà remplie, sans
erreur. Les valeurs de contrôle ont été vérifiées par un second calcul
indépendant, fait directement sur les CSV : les deux donnent les mêmes
chiffres.

10. DÉCLARATION RELATIVE À L'UTILISATION DE L'INTELLIGENCE ARTIFICIELLE
---------------------------------------------------------------------

Dans le cadre de ce projet, des outils d'intelligence artificielle générative ont été utilisés comme outils d'assistance au développement.

Leur utilisation a notamment pu concerner :
- L'aide à la compréhension de certaines notions SQL et Oracle.
- L'assistance à la rédaction, à la reformulation et à la structuration de la documentation.
- L'aide à l'identification et à la résolution de certaines erreurs rencontrées lors du développement et de l'exécution des scripts SQL.
- La clarification de certaines méthodes de chargement, de normalisation et de contrôle des données.

Les propositions générées par ces outils ont été analysées, adaptées et vérifiées par les membres du groupe. Les scripts SQL ont été exécutés dans Oracle SQL Developer et les résultats ont fait l'objet de contrôles, notamment par comparaison avec un calcul indépendant effectué directement à partir des fichiers CSV.

L'intelligence artificielle a constitué un outil d'assistance et non un substitut au travail de conception, de développement, de vérification et de validation réalisé par les membres du groupe.

Les membres du groupe restent responsables du contenu final, des choix techniques et des résultats présentés dans ce projet.
