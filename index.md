---
title: Interoperabilita Kamailio a Asterisk (UDP, TCP, TLS)
---

# Interoperabilita open-source řešení: Kamailio + Asterisk

**Předmět:** VoIP, VŠB-TU Ostrava, téma 2
**Autoři:** Jan Zapletal, *(doplňte jméno spolupracovníka)*
**Repozitář:** <https://github.com/JanZapletal13/VoIP_Projekt>

## 1. Úvod

Cílem projektu je propojit SIP proxy **Kamailio** a PBX **Asterisk** trunkem a porovnat signalizaci přes tři transporty: **UDP**, **TCP** a **TLS**. Obě ústředny běží v Docker kontejnerech na společné síti `172.20.0.0/24` (Kamailio `172.20.0.10`, Asterisk `172.20.0.20`). Provoz zachytává `tcpdump` ve stejném síťovém namespace jako Kamailio, takže vidí jak klienta, tak trunk. Zachycené soubory analyzujeme ve Wiresharku.

## 2. Současný stav problematiky

- **SIP** (RFC 3261) může běžet nad UDP, TCP i TLS. UDP je výchozí a nejjednodušší, spolehlivost řeší SIP sám retransmisemi (časovač T1 = 500 ms). TCP přidává spolehlivý spojený přenos a vhodné je pro velké zprávy a trvalá spojení mezi servery. TLS (RFC 5246, RFC 8446) přidává šifrování a autentizaci serveru.
- **Kamailio** je SIP proxy bez médií. Směruje požadavky podle skriptu a nedrží hovor. **Asterisk** je PBX, který hovor ukončuje, obsluhuje dialplan a média, v moderních verzích přes kanálový ovladač **PJSIP**.
- Typické zapojení: Kamailio vpředu jako vstupní proxy a rozdělovač zátěže, Asterisk za ním jako aplikační server.
- TLS 1.0 a 1.1 jsou formálně zastaralé (RFC 8996), proto je dohoda o verzi a šifře mezi implementacemi důležitá součást interoperability.

## 3. Konfigurace

### 3.1 Architektura

```
SIPp (klient) --UDP/TCP--> Kamailio 172.20.0.10 --trunk UDP/TCP/TLS--> Asterisk 172.20.0.20
                                  |
                          tcpdump (sdílený namespace, rozhraní eth0)
```

Všechno spouští `docker-compose.yml`, protokol trunku se volí proměnnou `TRUNK_PROTO` (`udp`, `tcp`, `tls`) a `TRUNK_PORT`. Test automatizuje `run-test.sh` (SIPp scénář `uac`: INVITE na číslo 100, 3 s pauza, BYE).

### 3.2 Kamailio

Konfigurace je šablona `kamailio.cfg.tpl`, do které `envsubst` dosadí protokol a port trunku. Podstatné části:

```
enable_tls=yes
listen=udp:0.0.0.0:5060
listen=tcp:0.0.0.0:5060
listen=tls:0.0.0.0:5061
loadmodule "tm.so"  loadmodule "rr.so"  loadmodule "siputils.so"  loadmodule "tls.so"
modparam("tls", "config", "/etc/kamailio/tls.cfg")
...
$du = "sip:172.20.0.20:${TRUNK_PORT};transport=${TRUNK_PROTO}";
route(RELAY);   # t_relay() na trunk
```

Požadavky uvnitř dialogu se správnou hlavičkou `Route` jdou přes `loose_route()`, ostatní (ACK a BYE ze SIPp bez `Route`) se posílají na trunk. TLS: `tls.cfg` (server `TLSv1.2+`, klient `TLSv1.2`, certifikáty z vlastní CA vygenerované `gen-certs.sh`).

### 3.3 Asterisk

Tři transporty PJSIP, endpoint `kamailio` identifikovaný podle IP adresy `172.20.0.10`:

```
[transport-udp] type=transport protocol=udp bind=0.0.0.0:5060
[transport-tcp] type=transport protocol=tcp bind=0.0.0.0:5060
[transport-tls] type=transport protocol=tls bind=0.0.0.0:5061
                cert_file=... priv_key_file=... ca_list_file=... method=tlsv1_2
[kamailio] type=endpoint context=from-kamailio allow=ulaw,alaw direct_media=no
[kamailio-identify] type=identify endpoint=kamailio match=172.20.0.10
```

Dialplan `from-kamailio`: číslo `100` (Answer, Milliwatt), `200` (Answer, Echo).

### 3.4 Wireshark filtry

`sip` (čitelná signalizace UDP/TCP), `tls.handshake` (handshake), `ip.addr==172.20.0.10 && ip.addr==172.20.0.20` (jen trunk), Telephony → VoIP Calls → Flow Sequence.

### 3.5 Postup práce a problémy, které jsme řešili

| Problém | Příčina | Řešení |
|---|---|---|
| Balíček `asterisk` se nedal nainstalovat | Debian 12 ho neobsahuje | Základní image Ubuntu 24.04 |
| Kamailio spadlo při startu: `unknown command has_totag` | nenačtený modul `siputils` | `loadmodule "siputils.so"` |
| SIPp: `404 Not here` na BYE | SIPp bez `rrs` neposílá `Route` | fallback na trunk pro in-dialog požadavky bez `Route` |
| TLS nefungovalo (`tls support is disabled`) | chybělo `enable_tls=yes` | doplněno |
| SIPp jako TLS klient se nepřipojil | příčina nezjištěna | klientský úsek TLS ověřen přes `openssl s_client` |
| TLS trunk Kamailio → Asterisk selhal | viz 4.3 | zdokumentováno, nevyřešeno |

## 4. Důkazy a měření

### 4.1 Zachycené soubory

Všechny jsou v adresáři `captures/`: `trunk-udp.pcap`, `trunk-tcp.pcap`, `client-tls.pcap` (úsek klient → Kamailio přes TLS), `trunk-tls-FAILED-handshake.pcap` (neúspěšný pokus o TLS trunk) a logy `kamailio-*.log`, `asterisk-tls.log`.

### 4.2 Výsledky

- **UDP a TCP trunk:** hovor se úspěšně navázal a ukončil (SIPp: `Successful call 1`, `Failed call 0`). V pcapu je čitelný INVITE, 100 Trying, 200 OK, ACK, BYE. V jednom běhu SIPp naměřil dobu do 200 OK 14 ms (UDP) a 9 ms (TCP).
- **TLS, úsek klient → Kamailio:** `openssl s_client` navázal TLS 1.2 i 1.3 s ověřeným certifikátem, SIP OPTIONS dostal odpověď `200 OK`. V pcapu je vidět TCP handshake a TLS handshake, samotná signalizace uvnitř je zašifrovaná (filtr `sip` nic nenajde). To je hlavní rozdíl proti UDP a TCP.
- **Asterisk samostatně:** `openssl s_client` k portu 5061 vrátil TLS 1.2 a `Verification: OK`.

### 4.3 TLS trunk Kamailio → Asterisk (nevyřešeno)

Trunk přes TLS se nepodařilo zprovoznit. V zachyceném handshaku Kamailio nabídl TLS 1.2, Asterisk odpověděl **TLS 1.0** se šifrou `TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA` a Kamailio (klient nastavený přesně na TLS 1.2) spojení ukončil alertem `protocol_version` (70). Při jiných nastaveních jsme viděli i alert `illegal_parameter` (47) a při vynucené RSA výměně klíčů alert `handshake_failure` (40). Důvod, proč Asterisk volí TLS 1.0, jsme nezjistili. Vyzkoušená nastavení jsou ve skriptu `tls-matrix.sh`.

{% include_relative measure.sh %}

## 5. Vlastní názor a přínos

*(Návrh, upravte vlastními slovy, u obhajoby budete tvrzení obhajovat.)*

UDP je pro trunk uvnitř důvěryhodné sítě nejlevnější a v našem měření nejjednodušší, ale nechrání před odposlechem a spoléhá na retransmise SIP. TCP přidá spolehlivost a trvalé spojení za cenu handshaku, signalizace je stále čitelná. TLS jako jediný chrání důvěrnost, ale v praxi nejvíc závisí na shodě obou implementací v nastavení verze a šifer, což potvrdil i náš neúspěšný pokus. Naším přínosem je reprodukovatelný testbed (Docker, skripty, zachytávání v jednom namespace), kterým lze transporty porovnávat jedním příkazem, a zdokumentovaný postup diagnostiky TLS handshaku.

## 6. Závěr

UDP a TCP trunk mezi Kamailiem a Asteriskem fungují a jsou doložené pcapy. TLS je ověřené na obou koncích zvlášť a na úseku klient → Kamailio, společný TLS trunk se nepodařilo zprovoznit kvůli neshodě v dohodě o verzi. Další krok by byl zjistit, proč Asterisk volí TLS 1.0, například porovnáním s jinou verzí Asterisku nebo knihovny OpenSSL.

## 7. Reference

- RFC 3261, SIP: Session Initiation Protocol, <https://www.rfc-editor.org/rfc/rfc3261>
- RFC 5246, TLS 1.2, <https://www.rfc-editor.org/rfc/rfc5246>
- RFC 8446, TLS 1.3, <https://www.rfc-editor.org/rfc/rfc8446>
- RFC 8996, Deprecating TLS 1.0 and 1.1, <https://www.rfc-editor.org/rfc/rfc8996>
- Dokumentace Kamailio, <https://www.kamailio.org/docs/>
- Dokumentace Asterisk (PJSIP), <https://docs.asterisk.org/>
- SIPp, <https://sipp.sourceforge.net/>
- Wireshark, <https://www.wireshark.org/docs/>
