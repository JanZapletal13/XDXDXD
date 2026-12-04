#!/bin/sh
set -e
mkdir -p captures
docker compose build
for p in udp tcp; do
  t=u1; [ "$p" = tcp ] && t=t1
  export TRUNK_PROTO=$p TRUNK_PORT=5060
  docker compose up -d --force-recreate kamailio sniffer
  sleep 5
  docker compose run --rm -T sipp -sn uac -s 100 -m 1 -d 3000 -t $t kamailio:5060
  sleep 1
  docker compose stop sniffer
  docker compose logs kamailio > captures/kamailio-$p.log
done
docker compose down
echo "Hotovo, pcap soubory jsou v ./captures"
