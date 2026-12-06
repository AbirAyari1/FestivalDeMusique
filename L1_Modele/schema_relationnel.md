# L1 · Modèle — Schéma relationnel

PERSONNE (**id_personne**, nom, prenom)

SPECTATEUR (**#id_personne**, email, telephone, date_inscription, #id_scene)

ARTISTE (**#id_personne**, nom_de_scene, type_artiste, genre_musical, label_production)

BILLET (**id_billet**, date_billet, nb_places, montant, statut, #id_spectateur, #id_billet_groupe, #id_concert)

CONCERT (**id_concert**, libelle, categorie, debut, duree_minutes, capacite, prix_unitaire, #id_scene)

SCENE (**id_scene**, nom, ville, role)

JOUER (**#id_personne, #id_concert**, ordre_de_passage, cachet)