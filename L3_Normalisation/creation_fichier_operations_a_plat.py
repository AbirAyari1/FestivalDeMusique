"""
L3 · Normalisation — création du fichier des opérations « à plat »

Jointure de billets.csv avec spectateurs.csv (usager) et concerts.csv
(ressource), sur les fichiers bruts, défauts compris.

Usage :
    python3 creation_fichier_operations_a_plat.py [dossier_des_csv]

Par défaut, les CSV sont cherchés dans le dossier data/ à la racine du dépôt.
Le fichier produit, operations_a_plat.csv, est écrit à côté de ce script.
"""
import sys
from pathlib import Path

import pandas as pd

ICI = Path(__file__).resolve().parent
DOSSIER_CSV = Path(sys.argv[1]) if len(sys.argv) > 1 else ICI.parent / "data"


def lire(nom):
    # Tout en texte : on garde les valeurs exactes du fichier
    # (zéro initial du téléphone, montants, identifiants, cases vides).
    return pd.read_csv(DOSSIER_CSV / nom, sep=",", encoding="utf-8",
                       dtype=str, keep_default_na=False)


# Chargement des 3 fichiers CSV
df_billets = lire("billets.csv")
df_spectateurs = lire("spectateurs.csv")
df_concerts = lire("concerts.csv")

# Renommage des colonnes pour éviter les confusions
df_spectateurs = df_spectateurs.rename(columns={"id_scene": "id_scene_spectateur"})
df_concerts = df_concerts.rename(columns={"id_scene": "id_scene_concert"})

# Construction du fichier à plat par jointures successives (LEFT JOIN) :
# chaque billet est conservé, même si son usager ou sa ressource n'existe pas
df_plat = pd.merge(df_billets, df_spectateurs, on="id_spectateur", how="left")
df_plat = pd.merge(df_plat, df_concerts, on="id_concert", how="left")

# Ordre des colonnes de la relation OPERATIONS
colonnes_finales = [
    "id_billet", "date_billet", "nb_places", "montant", "statut", "id_groupe",
    "id_spectateur", "nom", "prenom", "email", "telephone", "ville",
    "date_inscription", "id_scene_spectateur",
    "id_concert", "libelle", "categorie", "debut", "duree_minutes", "capacite",
    "prix_unitaire", "id_scene_concert",
]
df_plat = df_plat[colonnes_finales]

# Exportation du résultat final dans un nouveau fichier CSV
sortie = ICI / "operations_a_plat.csv"
df_plat.to_csv(sortie, index=False, sep=",", encoding="utf-8")

print(f"Le fichier contient {len(df_plat)} lignes et {len(df_plat.columns)} colonnes.")
