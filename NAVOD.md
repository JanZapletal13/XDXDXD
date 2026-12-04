# Návod: Kamailio + Asterisk (UDP, TCP, TLS)

Společný postup pro dva lidi. U každého kroku je psáno, kdo ho dělá:

- **U1** = Uživatel 1 (Jan): Kamailio, měření, web, video
- **U2** = Uživatel 2: Asterisk, TLS diagnostika, kontrola na druhém notebooku
- **Oba** = každý na svém notebooku

Termín odevzdání: **4. 12. 2026 do půlnoci**. Obhajoba: 13. týden, max. 6 min, každý samostatně (cca 3 min).

## Pravidla týmu

1. Pracuje se v **soukromém repu** `XDXDXD`. Každý commituje pod svým jménem.
2. Před každým pushem: `git pull --rebase`, a teprve potom `git push`.
3. **Nikdy** nepushujte `certs/` (klíče). Je v `.gitignore`.
4. Do `docs/index.md` pište každý do svých sekcí (viz krok 6), aby nevznikaly konflikty.
5. Nic nevymýšlejte: do dokumentace patří jen to, co jste sami naměřili nebo viděli.

## Krok 0: Příprava (Oba)

```sh
git --version
docker --version
docker info > /dev/null && echo "Docker běží"
git config --global user.name "JMENO PRIJMENI"
git config --global user.email "EMAIL-z-GitHubu-nebo-noreply"
```

Docker Desktop musí běžet. Wireshark: stáhnout z wireshark.org.

## Krok 1: Přístup k repu

**U1:** GitHub → repo `XDXDXD` → Settings → Collaborators → Add people → uživatel U2.
**U2:** přijmout pozvánku (e-mail nebo github.com/notifications), vytvořit token: GitHub → Settings → Developer settings → Personal access tokens → Tokens (classic) → zaškrtnout `repo`. Token se zadává místo hesla.

**U2:**
```sh
mkdir -p ~/voip && cd ~/voip
git clone https://github.com/JanZapletal13/XDXDXD.git voip-private
cd voip-private
```
**U1** už repo má v `~/voip/voip-private`, jen udělá `git pull`.

## Krok 2: Spuštění testu UDP a TCP (Oba)

```sh
cd ~/voip/voip-private
git pull
./gen-certs.sh
./run-test.sh
ls -la captures
```

Správně: u UDP i TCP `Successful call 1`, `Failed call 0`, v `captures/` jsou `trunk-udp.pcap` a `trunk-tcp.pcap`. První build trvá několik minut.

**U2:** po testu vrátit zpět soubory, které přepsal váš běh:
```sh
git checkout -- captures/
git status --short
```
`git status` má být prázdný. Cílem je ověřit, že projekt běží i na druhém notebooku, ne přepsat Janovy pcapy.

## Krok 3: Zachycení TLS signalizace klient → Kamailio (U1)

Vytvořit soubor `tls-capture.sh`:

```sh
cat > tls-capture.sh <<'EOF'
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
EOF
chmod +x tls-capture.sh
./tls-capture.sh
```

Správně: v terminálu přijde `SIP/2.0 200 OK` a vznikne `captures/client-tls.pcap`. Skript je odvozený z příkazů, které už fungovaly, ale s `timeout` jsme ho takhle nespouštěli. Ve Wiresharku: filtr `tls.handshake` ukáže handshake, filtr `sip` nic nenajde.

```sh
git add -A
git commit -m "Skript pro zachycení TLS signalizace klient-Kamailio, pcap"
git pull --rebase
git push
```

## Krok 4: Měření z pcapů (U1)

```sh
cd ~/voip/voip-private
git pull
./measure.sh
git add -A
git commit -m "Měření: počty paketů a bajtů, časy z pcapů"
git pull --rebase
git push
```

Skript vytvoří `docs/mereni.md`. Pokud je v tabulce `n/a` nebo skončí chybou, pošlete výstup Claudovi.

## Krok 5: TLS trunk Kamailio → Asterisk (U2, souběžně s krokem 4)

Problém: při handshaku Asterisk vybere TLS 1.0 a Kamailio ho odmítne alertem 70. Příčina není známá. Postup:

```sh
cd ~/voip/voip-private
docker compose up -d asterisk
sleep 4
docker compose exec asterisk asterisk -V
docker compose exec asterisk asterisk -rx "pjsip show transport transport-tls"
docker compose exec asterisk sh -c "openssl version; grep -iE 'MinProtocol|CipherString|SECLEVEL' /etc/ssl/openssl.cnf"
docker compose down
```

Výstup pošlete Claudovi a navrhne další krok. Cokoli zjistíte, zapíše U2 do sekce 4.3 dokumentace. Pokud se to nepodaří, zůstane tam poctivý popis neúspěšného pokusu.

## Krok 6: Dokumentace (`docs/index.md`)

| Sekce | Kdo |
|---|---|
| Hlavička (jména autorů), 1 Úvod, 2 Současný stav | U1 |
| 3.2 Kamailio | U1 |
| 3.3 Asterisk | U2 |
| 3.5 Problémy | oba (každý své řádky) |
| 4 Důkazy a měření (4.1, 4.2) | U1, doplnit výsledky |
| 4.3 TLS trunk | U2 |
| 5 Vlastní názor | každý svůj odstavec, vlastními slovy |
| 6 Závěr, 7 Reference | U1, U2 zkontroluje |

Povinné sekce ze zadání: Název, Úvod, Současný stav, Podrobný popis konfigurace, Vlastní názor, Závěr, Reference. Zkontrolujte také, že web odkazuje na repo, pcapy, měření a video.

## Krok 7: Video a obhajoba

**Video 2 až 3 min (U1, nahrávání: Shift+Cmd+5):**
1. `./run-test.sh`, hotový hovor přes UDP a TCP (cca 40 s)
2. Wireshark, `trunk-udp.pcap`, filtr `sip`: INVITE, 200 OK, ACK, BYE
3. `client-tls.pcap`: filtr `tls.handshake`, a pak `sip` (nic nenajde)
4. Co se nepovedlo: TLS trunk (alert 70)

Video nahrajte jako Release v repu nebo na jiný hosting a odkaz dejte do dokumentace.

**Obhajoba (každý 3 min):**
- **U1:** architektura, Kamailio konfigurace, živě `./run-test.sh` a pcap UDP/TCP, TLS kontrast
- **U2:** konfigurace Asterisku, analýza neúspěšného TLS handshaku, co jsme zkoušeli, co dál
- Záloha: video a pcapy otevřené předem ve Wiresharku

Každý může dostat otázku na část toho druhého. Projděte si spolu jednou celý hovor ve Wiresharku (Telephony → VoIP Calls → Flow Sequence).

## Krok 8: Závěrečná kontrola čerstvým klonem (U2)

```sh
cd /tmp
git clone https://github.com/JanZapletal13/XDXDXD.git kontrola
cd kontrola
./gen-certs.sh && ./run-test.sh
```

## Krok 9: Odevzdání

Zadání kontroluje odevzdávací repo `VoIP_Projekt` (postupná historie commitů, web, důkazy). Kdy a co do něj přesunete, rozhodne U1. Skript `sync-from-private.sh` ve složce `voip-submit` nabídne commity z privátního repa a přesune jen ty, které odsouhlasíte. Po přesunu zkontrolujte `git log --format='%h %ad %cd %s' --date=short`. Data commitů nepřepisujte.

## Časté chyby

| Příznak | Příčina | Řešení |
|---|---|---|
| `Password authentication is not supported` | zadáno heslo | zadat token |
| `Package 'asterisk' has no installation candidate` | image Debian | Dockerfile musí mít `FROM ubuntu:24.04` |
| Kamailio: `unknown command has_totag` | chybí modul | `loadmodule "siputils.so"` |
| `tls support is disabled` | chybí `enable_tls=yes` | doplnit do `kamailio.cfg.tpl` |
| SIPp: `404 Not here` na BYE | chybí `Route` | fallback na trunk v konfiguraci |
| `cannot join network namespace of a non running container` | Kamailio spadlo | `docker compose logs kamailio` |
| `Could not resolve host` | výpadek sítě | opakovat, případně hotspot |
| `zsh: command not found: #` | vložen komentář | neškodné |
