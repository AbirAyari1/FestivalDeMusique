#!/bin/bash
# Initialise les replica sets (un membre chacun) puis déclare les shards.
set -e
attendre() { until mongosh --quiet --host "$1" --eval 'db.adminCommand({ping:1}).ok' >/dev/null 2>&1; do sleep 2; done; }
init_rs() { # hote:port nom_rs [configsvr]
  attendre "$1"
  if mongosh --quiet --host "$1" --eval 'try { rs.status().ok } catch (e) { 0 }' | grep -q 1; then
    echo "deja initialise : $1"
  else
    mongosh --quiet --host "$1" --eval "rs.initiate({_id: '$2', ${3:+configsvr: true,} members: [{_id: 0, host: '$1'}]})"
    echo "initialise : $1"
  fi
}
init_rs configsvr1:27017 configrs oui
init_rs shard1a:27018 shard1-rs
init_rs shard2a:27019 shard2-rs
init_rs shard3a:27020 shard3-rs
attendre mongos:27017
until mongosh --quiet --host mongos:27017 --eval '
  sh.addShard("shard1-rs/shard1a:27018");
  sh.addShard("shard2-rs/shard2a:27019");
  sh.addShard("shard3-rs/shard3a:27020");' >/dev/null 2>&1; do sleep 3; done
echo "Shards : $(mongosh --quiet --host mongos:27017 --eval 'db.adminCommand({listShards:1}).shards.map(s => s._id).join(", ")')"
echo "Cluster pret : docker exec -it mongos mongosh"
