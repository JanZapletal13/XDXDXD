#!/bin/sh
set -e
mkdir -p captures
[ -d certs ] || ./gen-certs.sh
docker compose down
docker compose build
for p in udp tcp tls; do
  case $p in
    udp) port=5060; t=u1; extra="" ;;
    tcp) port=5060; t=t1; extra="" ;;
    tls) port=5061; t=l1; extra="-tls_cert /certs/client.crt -tls_key /certs/client.key" ;;
  esac
  export TRUNK_PROTO=$p TRUNK_PORT=$port
  docker compose up -d --force-recreate asterisk kamailio sniffer
  sleep 5
  docker compose run --rm -T sipp -sn uac -s 100 -m 1 -d 3000 -t $t $extra kamailio:$port
  sleep 1
  docker compose stop sniffer
  docker compose logs kamailio > captures/kamailio-$p.log
done
docker compose down
echo "Hotovo, pcap soubory jsou v ./captures"
