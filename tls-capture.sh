#!/bin/sh
cd "$(dirname "$0")"
export TRUNK_PROTO=udp TRUNK_PORT=5060
docker compose down
docker compose up -d --force-recreate asterisk kamailio
sleep 5
KC=$(docker compose ps -q kamailio)
docker run -d --rm --name cap --net container:$KC --cap-add NET_RAW --cap-add NET_ADMIN \
  -v "$PWD/captures:/captures" nicolaka/netshoot \
  tcpdump -i eth0 -U -nn -w /captures/client-tls.pcap
sleep 2
docker run --rm --network voip-private_voip -v "$PWD/certs:/certs:ro" nicolaka/netshoot sh -c \
  '(printf "OPTIONS sip:100@172.20.0.10 SIP/2.0\r\nVia: SIP/2.0/TLS 172.20.0.99:5061;branch=z9hG4bK1\r\nMax-Forwards: 70\r\nFrom: <sip:test@172.20.0.99>;tag=1\r\nTo: <sip:100@172.20.0.10>\r\nCall-ID: tlstest1@172.20.0.99\r\nCSeq: 1 OPTIONS\r\nContact: <sip:test@172.20.0.99:5061;transport=tls>\r\nContent-Length: 0\r\n\r\n"; sleep 3) | timeout 10 openssl s_client -connect 172.20.0.10:5061 -CAfile /certs/ca.crt -tls1_2 -quiet'
sleep 1
docker stop cap
docker compose down
ls -la captures/client-tls.pcap
