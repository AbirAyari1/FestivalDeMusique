// 1. Activer le sharding sur la base
sh.enableSharding("festival");

// 2. Associer les shards aux zones
sh.addShardToZone("shard1-rs", "NordZone");
sh.addShardToZone("shard2-rs", "SudZone");
sh.addShardToZone("shard3-rs", "EstZone");

// 3. Definir les plages de donnees par site
sh.updateZoneKeyRange(
  "festival.spectateurs",
  { SITE: "NORD", ID_PERSONNE: MinKey },
  { SITE: "NORD\0", ID_PERSONNE: MinKey },
  "NordZone"
);

sh.updateZoneKeyRange(
  "festival.spectateurs",
  { SITE: "SUD", ID_PERSONNE: MinKey },
  { SITE: "SUD\0", ID_PERSONNE: MinKey },
  "SudZone"
);

sh.updateZoneKeyRange(
  "festival.spectateurs",
  { SITE: "EST", ID_PERSONNE: MinKey },
  { SITE: "EST\0", ID_PERSONNE: MinKey },
  "EstZone"
);

// 4. Creer l'index correspondant a la cle
db.getSiblingDB("festival").spectateurs.createIndex({
  SITE: 1,
  ID_PERSONNE: 1
});

// 5. Activer le sharding de la collection
sh.shardCollection(
  "festival.spectateurs",
  { SITE: 1, ID_PERSONNE: 1 }
);

// 6. Verifier la repartition
db.getSiblingDB("festival").spectateurs.aggregate([
  {
    $group: {
      _id: "$SITE",
      nombre: { $sum: 1 }
    }
  },
  { $sort: { _id: 1 } }
]);

// 7. Verifier le cluster
sh.status();
