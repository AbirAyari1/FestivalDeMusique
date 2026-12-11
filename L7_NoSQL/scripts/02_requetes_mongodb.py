from pymongo import MongoClient

client = MongoClient("mongodb://localhost:27022/")
db = client["festival_l7"]
collection = db["concerts"]

def afficher_concerts(concerts):
    for c in concerts:
        print(
            f"{c['id_concert']} | {c['libelle']} | "
            f"{c['categorie']} | Scene {c['id_scene']} | "
            f"{c['debut']} | {c['prix_unitaire']} EUR"
        )


# REQUETE 1 : Concerts de la scene 4
print("\n=== REQUETE 1 : Concerts de la scene 4 ===")

resultats = collection.find(
    {"id_scene": 4}
).sort("id_concert", 1)

print("Nombre de concerts :", collection.count_documents({"id_scene": 4}))
afficher_concerts(resultats)


# REQUETE 2 : Concerts de categorie jazz
print("\n=== REQUETE 2 : Concerts de categorie jazz ===")

resultats = collection.find(
    {"categorie": "jazz"}
).sort("id_concert", 1)

print("Nombre de concerts :", collection.count_documents({"categorie": "jazz"}))
afficher_concerts(resultats)


# REQUETE 3 : Les 5 premiers concerts par date
print("\n=== REQUETE 3 : Les 5 premiers concerts par date ===")

resultats = collection.find().sort("debut", 1).limit(5)
afficher_concerts(resultats)

client.close()