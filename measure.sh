#!/bin/sh
# Spuštění z kořene repa:  ./measure.sh   ->  vytvoří docs/mereni.md
cd "$(dirname "$0")"
mkdir -p docs
OUT=docs/mereni.md

tsh() { f=$1; shift; docker run --rm -v "$PWD/captures:/c" nicolaka/netshoot tshark -r "/c/$f" "$@" 2>/dev/null; }
TRUNK='(ip.src==172.20.0.10 && ip.dst==172.20.0.20) || (ip.src==172.20.0.20 && ip.dst==172.20.0.10)'

{
echo "## Naměřené hodnoty"
echo
echo "Zdroj: soubory v adresáři captures, vygenerováno skriptem measure.sh. Jeden hovor (INVITE, 3 s pauza, BYE), úsek trunku Kamailio ↔ Asterisk."
echo
echo "| Protokol | Paketů | Bajtů | SIP zpráv | INVITE → 200 OK (ms) | Od prvního paketu do INVITE (ms) |"
echo "|---|---|---|---|---|---|"
for p in udp tcp; do
  f=trunk-$p.pcap
  [ -f "captures/$f" ] || continue
  N=$(tsh $f -Y "$TRUNK" -T fields -e frame.len | awk '{n++; b+=$1} END{print n+0, b+0}')
  S=$(tsh $f -Y "sip && ($TRUNK)" -T fields -e frame.number | wc -l | tr -d ' ')
  L=$(tsh $f -Y "$TRUNK" -T fields -e frame.time_epoch -e sip.Method -e sip.Status-Code -e sip.CSeq.method | awk -F'\t' '
    NR==1 {first=$1}
    $2=="INVITE" && !i {i=$1}
    $3=="200" && $4=="INVITE" && !o {o=$1}
    END { if (i && o) printf "%.1f %.1f", (o-i)*1000, (i-first)*1000; else printf "n/a n/a" }')
  echo "| ${p} | $(echo $N | cut -d' ' -f1) | $(echo $N | cut -d' ' -f2) | $S | $(echo $L | cut -d' ' -f1) | $(echo $L | cut -d' ' -f2) |"
done
echo
echo "Poznámka: jde o jeden běh na jednom notebooku, hodnoty jsou orientační, ne statistické."

if [ -f captures/client-tls.pcap ]; then
  f=client-tls.pcap
  echo
  echo "### TLS (úsek klient → Kamailio, port 5061, jeden SIP OPTIONS)"
  echo
  PK=$(tsh $f -Y "tcp.port==5061" -T fields -e frame.len | awk '{n++; b+=$1} END{print n+0, "paketů,", b+0, "bajtů"}')
  CL=$(tsh $f -Y "sip" -T fields -e frame.number | wc -l | tr -d ' ')
  echo "- Provoz na portu 5061: $PK"
  echo "- Čitelných SIP zpráv v zachyceném provozu (filtr sip): $CL"
  echo "- Handshake (číslo rámce, odesílatel, typ zprávy: 1 ClientHello, 2 ServerHello, 11 Certificate, 12 ServerKeyExchange, 14 ServerHelloDone, 16 ClientKeyExchange, 20 Finished):"
  echo
  echo '```'
  tsh $f -Y "tls.handshake" -T fields -e frame.number -e ip.src -e tls.handshake.type
  echo '```'
fi

if [ -f captures/trunk-tls-FAILED-handshake.pcap ]; then
  echo
  echo "### TLS na trunku Kamailio → Asterisk (neúspěšný handshake)"
  echo
  echo '```'
  tsh trunk-tls-FAILED-handshake.pcap -Y "tls" -T fields -e frame.number -e ip.src -e tls.handshake.type -e tls.handshake.ciphersuite -e tls.alert_message.desc
  echo '```'
fi
} > "$OUT"

echo "Hotovo: $OUT"
cat "$OUT"
