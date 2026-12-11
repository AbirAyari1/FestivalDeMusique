import redis

r = redis.Redis(host="localhost", port=6379, decode_responses=True)

def afficher_concerts(ids, trier=True):
    if trier:
        ids = sorted(ids, key=lambda x: int(x))

    for concert_id in ids:
        concert = r.hgetall(f"concert:{concert_id}")
        if concert:
            print(f"{concert['id_concert']} | {concert['libelle']} | "
                  f"{concert['categorie']} | Scene {concert['id_scene']} | "
                  f"{concert['debut']} | {concert['prix_unitaire']} EUR")

print("\n=== REQUETE 1 : Concerts de la scene 4 ===")
ids = r.smembers("concerts:site:4")
print("Nombre de concerts :", len(ids))
afficher_concerts(ids)

print("\n=== REQUETE 2 : Concerts de categorie jazz ===")
ids = r.smembers("concerts:categorie:jazz")
print("Nombre de concerts :", len(ids))
afficher_concerts(ids)

print("\n=== REQUETE 3 : Les 5 premiers concerts par date ===")
ids = r.zrange("concerts:par_date", 0, 4)
afficher_concerts(ids, trier=False)
