# L3 · Normalisation

## Le fichier des opérations « à plat » (avec les attributs spectateur et concert)

Une opération est caractérisée par :

- les attributs du fichiers billet.csv : id_billet, date_billet, nb_places, montant, statut, id_groupe.
- les attributs des usagers (spectateur.csv) : id_spectateur, nom, prenom, email, telephone, ville, date_inscription, id_scene.
- les attributs des ressources (concert.csv) : id_concert, libelle, categorie, id_scene, debut, duree_minutes, capacité, prix_unitaire.
- le site d'une opération est celui de sa ressource : id_scene (concert.csv).

Par jointure de ces trois fichiers csv on obtient le fichier des opérations "à plat" suivant :

OPERATIONS (id_billet, date_billet, nb_places, montant, statut, id_groupe, id_spectateur, nom, prenom, email, telephone, ville, date_inscription, id_scene_spectateur, id_concert, libelle, categorie, debut, duree_minutes, capacite, prix_unitaire, id_scene_concert)

Une opération est identifiée par sa clé primaire : id_billet.

Fichier : `operations_a_plat.zip` (385 149 lignes, 22 colonnes), produit par `creation_fichier_operations_a_plat.py`.

## Dépendances fonctionnelles du fichier des opérations « à plat »

- id_billet -> date_billet, nb_places, montant, statut, id_groupe, id_spectateur, id_concert
- id_spectateur -> nom, prenom, email, telephone, date_inscription, id_scene_spectateur
- id_scene_spectateur -> ville (la ville du spectateur est celle de sa scène de rattachement : vérifié sur les 21 962 lignes de spectateurs.csv)
- id_concert -> libelle, categorie, debut, duree_minutes, capacite, prix_unitaire, id_scene_concert

## Décomposition en 3NF

**1NF** : La table OPERATIONS est en 1NF car tous les attributs sont atomiques.

**2NF** : La table OPERATIONS est bien en 1NF. Pour que cette table soit en 2NF, tout attribut n'appartenant pas à la clé primaire doit dépendre de la totalité de la clé primaire. Ici, la clé primaire est composée uniquement de id_billet donc les attributs dépendent déjà tous de la totalité de la clé. La table OPERATIONS est donc déjà en 2NF.

**3NF** : La table OPERATIONS est bien en 2NF. Pour que cette table soit en 3NF, tout attribut non-clé ne doit dépendre d'un autre attribut non-clé. Or, ici on a :

- id_spectateur -> nom, prenom, email, telephone, date_inscription, id_scene_spectateur
- id_scene_spectateur -> ville
- id_concert -> libelle, categorie, debut, duree_minutes, capacite, prix_unitaire, id_scene_concert

Par conséquent, il existe des dépendances transitives : id_billet détermine id_spectateur, qui détermine id_scene_spectateur, qui détermine ville (id_billet -> id_spectateur -> id_scene_spectateur -> ville), et id_billet détermine id_concert, qui détermine les caractéristiques du concert. Pour décomposer la table OPERATIONS en 3NF, il faut créer les tables BILLET, SPECTATEUR, CONCERT et SCENE.

La ville n'est pas une caractéristique du spectateur, mais de la scène où il est rattaché : deux spectateurs rattachés à la même scène ont la même ville. Elle est donc conservée dans SCENE, et non dans SPECTATEUR.

On obtient alors les nouvelles tables suivantes :

- BILLET (id_billet, date_billet, nb_places, montant, statut, id_groupe, #id_spectateur, #id_concert)
- SPECTATEUR (id_spectateur, nom, prenom, email, telephone, date_inscription, #id_scene_spectateur)
- CONCERT (id_concert, libelle, categorie, debut, duree_minutes, capacite, prix_unitaire, #id_scene_concert)
- SCENE (id_scene, nom, ville, role)

## Dénormalisation assumée et justifiée

### Première dénormalisation

On observe une redondance concernant le montant d'une opération. En effet, l'attribut montant est stockée dans la table BILLET alors qu'il pourrait être calculé grâce à la multiplication de l'attribut prix_unitaire présent dans la table CONCERT par l'attribut nb_places présent dans la table BILLET. Cette double information représente donc une dénormalisation qui sera conservée ici.

Le montant d'une opération est une information qui sera consultée fréquemment notamment pour le calcul du total des ventes sur une journée par exemple ou pour calculer le chiffre d'affaires mensuel ou annuel. En supprimant cette redondance, il faudrait alors réaliser fréquemment une jointure entre les tables BILLET et CONCERT pour calculer le montant des opérations et ensuite calculer le chiffre d'affaires.

Par soucis de simplicité et d'accessibilité de cette donnée, on choisit de conserver cette redondance et donc cette dénormalisation de la table BILLET.

### Deuxième dénormalisation : le chiffre d'affaires agrégé

Le chiffre d'affaires par site et par catégorie (valeur C5, requête Q8) est recalculé à chaque consultation à partir des 384 542 billets, avec une jointure BILLET, CONCERT et SCENE. On le stocke une seconde fois, déjà agrégé, dans la vue matérialisée MV_CA_SITE_CATEGORIE (L5) : 15 lignes, qui répètent des informations déductibles des tables normalisées. C'est donc une dénormalisation, conservée ici.

Ce calcul alimente le tableau de bord des ventes, consulté souvent, en particulier pendant la mise en vente (15 661 opérations le 18/03/2026). Mesure sur notre base : 2 131 blocs lus pour le calcul sur les tables, contre 2 blocs avec la vue matérialisée. Oracle l'utilise même pour la requête écrite sur les tables (MAT_VIEW REWRITE ACCESS FULL).

Le prix de cette redondance est la fraîcheur : la vue est rafraîchie à la demande (REFRESH COMPLETE ON DEMAND), par exemple chaque nuit, et peut donc avoir quelques heures de retard. Cela convient à un tableau de bord. Ce ne serait pas le cas pour le contrôle de la jauge, qui reste calculé en direct (ADR-01).
