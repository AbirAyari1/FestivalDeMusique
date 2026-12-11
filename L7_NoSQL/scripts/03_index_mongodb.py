from pymongo import MongoClient

client = MongoClient("mongodb://localhost:27022/")
db = client["festival_l7"]
collection = db["concerts"]

collection.create_index("id_scene")
collection.create_index("categorie")
collection.create_index("debut")

print("Index MongoDB crees :")
for index in collection.list_indexes():
    print(index)

client.close()