import csv
import redis
from datetime import datetime

CSV_FILE = "L7_NoSQL/concerts.csv"

r = redis.Redis(host="localhost", port=6379, decode_responses=True)
r.ping()
print("Connexion Redis reussie.")

total = 0

with open(CSV_FILE, "r", encoding="utf-8-sig", newline="") as file:
    reader = csv.DictReader(file)

    with r.pipeline(transaction=True) as pipe:
        for row in reader:
            concert_id = row["id_concert"]
            date_debut = datetime.strptime(row["debut"], "%Y-%m-%d %H:%M:%S")

            pipe.hset(f"concert:{concert_id}", mapping={
                "id_concert": concert_id,
                "libelle": row["libelle"],
                "categorie": row["categorie"],
                "id_scene": row["id_scene"],
                "debut": row["debut"],
                "duree_minutes": row["duree_minutes"],
                "capacite": row["capacite"],
                "prix_unitaire": row["prix_unitaire"]
            })

            pipe.sadd(f"concerts:site:{row['id_scene']}", concert_id)
            pipe.sadd(f"concerts:categorie:{row['categorie']}", concert_id)
            pipe.zadd("concerts:par_date", {concert_id: date_debut.timestamp()})
            pipe.sadd("concerts:all", concert_id)
            total += 1

        pipe.execute()

print("--------------------------------")
print("IMPORT TERMINE")
print("Concerts importes :", total)
print("Concerts dans Redis :", r.scard("concerts:all"))
print("Index chronologique :", r.zcard("concerts:par_date"))
print("--------------------------------")
