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
- id_spectateur -> nom, prenom, email, téléphone, ville, date_inscription, id_scene_spectateur
- id_concert -> libelle, categorie, debut, duree_minutes, capacite, prix_unitaire, id_scene_concert

## Décomposition en 3NF

**1NF** : La table OPERATIONS est en 1NF car tous les attributs sont atomiques.

**2NF** : La table OPERATIONS est bien en 1NF. Pour que cette table soit en 2NF, tout attribut n'appartenant pas à la clé primaire doit dépendre de la totalité de la clé primaire. Ici, la clé primaire est composée uniquement de id_billet donc les attributs dépendent déjà tous de la totalité de la clé. La table OPERATIONS est donc déjà en 2NF.

**3NF** : La table OPERATIONS est bien en 2NF. Pour que cette table soit en 3NF, tout attribut non-clé ne doit dépendre d'un autre attribut non-clé. Or, ici on a :

- id_spectateur -> nom, prenom, email, téléphone, ville, date_inscription, id_scene_spectateur
- id_concert -> libelle, categorie, debut, duree_minutes, capacite, prix_unitaire, id_scene_concert

Par conséquent, il existe des dépendances transitives car id_billet détermine les attributs id_spectateur et id_concert. Pour décomposer la table OPERATIONS en 3NF, il faut créer les tables BILLET, SPECTATEUR et CONCERT.

On obtient alors les nouvelles tables suivantes :

- BILLET (id_billet, date_billet, nb_places, montant, statut, id_groupe, #id_spectateur, #id_concert)
- SPECTATEUR (id_spectateur, nom, prenom, email, telephone, ville, date_inscription, #id_scene_spectateur)
- CONCERT (id_concert, libelle, categorie, debut, duree_minutes, capacite, prix_unitaire, #id_scene_concert)

## Dénormalisation assumée et justifiée

### Première dénormalisation

On observe une redondance concernant le montant d'une opération. En effet, l'attribut montant est stockée dans la table BILLET alors qu'il pourrait être calculé grâce à la multiplication de l'attribut prix_unitaire présent dans la table CONCERT par l'attribut nb_places présent dans la table BILLET. Cette double information représente donc une dénormalisation qui sera conservée ici.

Le montant d'une opération est une information qui sera consultée fréquemment notamment pour le calcul du total des ventes sur une journée par exemple ou pour calculer le chiffre d'affaires mensuel ou annuel. En supprimant cette redondance, il faudrait alors réaliser fréquemment une jointure entre les tables BILLET et CONCERT pour calculer le montant des opérations et ensuite calculer le chiffre d'affaires.

Par soucis de simplicité et d'accessibilité de cette donnée, on choisit de conserver cette redondance et donc cette dénormalisation de la table BILLET.

### Deuxième dénormalisation

Dans le modèle relationnel de données proposé on observe aussi une redondance au niveau de l'héritage entre la table mère PERSONNE et les tables enfants SPECTATEUR et ARTISTE. En effet, les attributs nom et prenom sont stockés directement dans les tables SPECTATEUR et ARTISTE alors qu'ils pourraient être conservés uniquement dans la table mère PERSONNE. Cette répétition d'information représente donc une dénormalisation qui sera conservée ici.

L'identité d'un spectateur ou d'un artiste est une information qui sera consultée très fréquemment, notamment pour identifier l'usager lors de la création d'un billet, tout particulièrement pendant le pic de trafic lié à la mise en vente. En supprimant cette redondance, il faudrait alors réaliser systématiquement une jointure entre la table PERSONNE et la table SPECTATEUR (ou ARTISTE) pour connaître simplement le nom et le prénom de l'usager concerné.

Par soucis de performance en lecture et de rapidité d'accès à ces données lors des fortes charges, on choisit de conserver cette redondance et donc cette dénormalisation des tables enfants SPECTATEUR et ARTISTE.
