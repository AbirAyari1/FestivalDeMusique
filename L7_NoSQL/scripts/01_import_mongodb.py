import csv
from pymongo import MongoClient

CSV_FILE = "L7_NoSQL/concerts.csv"
MONGO_URI = "mongodb://localhost:27022/"

client = MongoClient(MONGO_URI)
db = client["festival_l7"]
collection = db["concerts"]

client.admin.command("ping")
print("Connexion MongoDB reussie.")

collection.delete_many({})

documents = []

with open(CSV_FILE, "r", encoding="utf-8-sig", newline="") as file:
    reader = csv.DictReader(file)

    for row in reader:
        document = {
            "id_concert": int(row["id_concert"]),
            "libelle": row["libelle"],
            "categorie": row["categorie"],
            "id_scene": int(row["id_scene"]),
            "debut": row["debut"],
            "duree_minutes": int(row["duree_minutes"]),
            "capacite": int(row["capacite"]),
            "prix_unitaire": float(row["prix_unitaire"])
        }
        documents.append(document)

if documents:
    collection.insert_many(documents)

print("--------------------------------")
print("IMPORT TERMINE")
print("Concerts importes :", len(documents))
print("Documents MongoDB :", collection.count_documents({}))
print("--------------------------------")

client.close()