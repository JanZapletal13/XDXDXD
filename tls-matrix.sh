#!/bin/sh
cd "$(dirname "$0")"
export TRUNK_PROTO=tls TRUNK_PORT=5061
for K in 'TLSv1.2+' 'TLSv1.2'; do
  for A in tlsv1_2 unspecified; do
    sed -E "s/^method = .*/method = $K/" kamailio/tls.cfg > kamailio/tls.cfg.tmp && mv kamailio/tls.cfg.tmp kamailio/tls.cfg
    sed -E "s/^method=.*/method=$A/" asterisk/pjsip.conf > asterisk/pjsip.conf.tmp && mv asterisk/pjsip.conf.tmp asterisk/pjsip.conf
    docker compose down >/dev/null 2>&1
    docker compose build >/dev/null 2>&1
    docker compose up -d --force-recreate asterisk kamailio >/dev/null 2>&1
    sleep 5
    OUT=$(docker compose run --rm -T sipp -sn uac -s 100 -m 1 -d 3000 -t u1 -timeout 12 kamailio:5060 2>&1)
    docker compose down >/dev/null 2>&1
    if echo "$OUT" | grep -qE 'Successful call +\| +[0-9]+ +\| +1 '; then
      echo "OK:   Kamailio method=$K, Asterisk method=$A"
      echo "Funkční kombinace je nastavena v tls.cfg a pjsip.conf."
      exit 0
    else
      echo "FAIL: Kamailio method=$K, Asterisk method=$A"
    fi
  done
done
echo "Žádná kombinace nefungovala."
exit 1
