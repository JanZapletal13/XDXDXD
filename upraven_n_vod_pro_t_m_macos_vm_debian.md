# Návod: Kamailio + Asterisk (UDP, TCP, TLS)

Společný postup pro dva lidi pracující odděleně (bez společné LAN) přes Git repozitář `XDXDXD`:

- **U1 (Jan, macOS):** Kamailio, zachycení TLS signalizace klient–Kamailio, měření, web, video
- **U2 (Pavel, VM Debian):** Asterisk, TLS diagnostika na trunku, ověření běhu v čistém Linuxu (Debian)
- **Oba:** každý na svém stroji, synchronizace přes Git

Termín odevzdání: **4. 12. 2026 do půlnoci**. Obhajoba: 13. týden, max. 6 min, každý samostatně (cca 3 min).

## Pravidla týmu

1. Pracuje se v **soukromém repu** `XDXDXD`. Každý commituje pod svým jménem.
2. Před každým pushem: `git pull --rebase`, a teprve potom `git push`.
3. **Nikdy** nepushujte `certs/` (privátní klíče). Složka je v `.gitignore`.
4. Do `docs/index.md` pište každý do svých sekcí (viz Krok 6), aby nevznikaly merge konflikty.
5. Nic nevymýšlejte: do dokumentace patří jen to, co jste sami naměřili nebo viděli.

---

## Krok 0: Příprava prostředí

### U1 (macOS – terminál)

```sh
git --version
docker --version
docker info > /dev/null && echo "Docker běží"
git config --global user.name "Jan Zapletal"
git config --global user.email "EMAIL-z-GitHubu-nebo-noreply"
```

Docker Desktop musí běžet. Wireshark: stáhnout z wireshark.org.

### U2 (VM Debian – terminál)

```sh
sudo apt-get update && sudo apt-get install -y git ca-certificates curl gnupg openssl
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/debian $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt-get update && sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
sudo usermod -aG docker "$USER" && newgrp docker
git config --global user.name "Pavel Strakoš"
git config --global user.email "EMAIL-z-GitHubu-nebo-noreply"
docker compose version
```

---

## Krok 1: Přístup k repu a stažení

### U1 (GitHub + macOS)

1. Na GitHubu otevřete repo `XDXDXD` → **Settings** → **Collaborators** → **Add people** → přidat uživatele U2.
2. V terminálu aktualizujte lokální repozitář:

```sh
cd ~/voip/voip-private
git pull
```

### U2 (GitHub + VM Debian)

1. Přijměte pozvánku na GitHubu (e-mail nebo `github.com/notifications`).
2. Vytvořte Personal Access Token: GitHub → **Settings** → **Developer settings** → **Personal access tokens** → **Tokens (classic)** → zaškrtnout `repo` (token se zadává místo hesla při `git push`).
3. Naklonujte repozitář do VM:

```sh
mkdir -p ~/voip && cd ~/voip
git clone https://github.com/JanZapletal13/XDXDXD.git voip-private
cd voip-private
```

---

## Krok 2: Spuštění testu UDP a TCP

### U1 (macOS)

```sh
cd ~/voip/voip-private
git pull
./gen-certs.sh
./run-test.sh
ls -la captures
```

### U2 (VM Debian – úprava `sed` pro Linux a lokální test)

```sh
cd ~/voip/voip-private
git pull
sed -i "s/sed -i ''/sed -i/g" tls-matrix.sh
chmod +x gen-certs.sh run-test.sh tls-matrix.sh
./gen-certs.sh
./run-test.sh
ls -la captures
```

Správně: u UDP i TCP `Successful call 1`, `Failed call 0`, v `captures/` jsou `trunk-udp.pcap` a `trunk-tcp.pcap`. První build trvá několik minut.

**U2:** po testu vraťte zpět soubory, které přepsal váš lokální běh (aby se nepřepisovaly existující záznamy v repu):

```sh
git checkout -- captures/
git status --short
```

*(Pokud jste upravili `sed -i` v `tls-matrix.sh` pro kompatibilitu s Linuxem, můžete tuto úpravu samostatně commitnout a pushnout.)*

---

## Krok 3: Zachycení TLS signalizace klient → Kamailio (U1)

**U1 (macOS):** vytvořit a spustit `tls-capture.sh`:

```sh
cd ~/voip/voip-private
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

Správně: v terminálu přijde `SIP/2.0 200 OK` a vznikne `captures/client-tls.pcap`. Ve Wiresharku filtr `tls.handshake` ukáže handshake, filtr `sip` nic nenajde.

```sh
git add -A
git commit -m "Skript pro zachycení TLS signalizace klient-Kamailio, pcap"
git pull --rebase
git push
```

---

## Krok 4: Měření z pcapů (U1)

**U1 (macOS):**

```sh
cd ~/voip/voip-private
git pull
./measure.sh
git add -A
git commit -m "Měření: počty paketů a bajtů, časy z pcapů"
git pull --rebase
git push
```

Skript vytvoří `docs/mereni.md`.

---

## Krok 5: TLS trunk Kamailio → Asterisk (U2, souběžně s krokem 4)

**U2 (VM Debian):**

Problém: při handshaku Asterisk vybere nekompatibilní verzi protokolu a Kamailio ho odmítne (alert 70). Diagnostika v kontejneru:

```sh
cd ~/voip/voip-private
git pull
docker compose up -d asterisk
sleep 4
docker compose exec asterisk asterisk -V
docker compose exec asterisk asterisk -rx "pjsip show transport transport-tls"
docker compose exec asterisk sh -c "openssl version; grep -iE 'MinProtocol|CipherString|SECLEVEL' /etc/ssl/openssl.cnf"
docker compose down
```

Zjištěné výstupy a případnou úpravu konfigurace (nebo dokumentovaný rozbor příčiny selhání) zapište do sekce `4.3` v `docs/index.md` a odešlete do repozitáře:

```sh
git add docs/index.md
git commit -m "TLS trunk: diagnostika a rozbor handshakeu Asterisk-Kamailio"
git pull --rebase
git push
```

---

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

---

## Krok 7: Video a obhajoba

**Video 2 až 3 min (U1, macOS nahrávání přes `Shift+Cmd+5`):**
1. `./run-test.sh`, hotový hovor přes UDP a TCP (cca 40 s)
2. Wireshark, `trunk-udp.pcap`, filtr `sip`: `INVITE`, `200 OK`, `ACK`, `BYE`
3. `client-tls.pcap`: filtr `tls.handshake`, a pak `sip` (nic nenajde)
4. Ukázka a vysvětlení TLS trunku (alert 70 / řešení)

Video nahrajte jako Release v repu nebo na externí hosting a odkaz vložte do dokumentace.

**Obhajoba (každý 3 min):**
- **U1:** architektura, Kamailio konfigurace, živě `./run-test.sh` a pcap UDP/TCP, TLS kontrast
- **U2:** konfigurace Asterisku, analýza TLS handshaku na trunku, co jsme zkoušeli a zjistili
- Záloha: video a pcapy otevřené předem ve Wiresharku

---

## Krok 8: Závěrečná kontrola čerstvým klonem (U2)

**U2 (VM Debian):**

```sh
rm -rf /tmp/kontrola
git clone https://github.com/JanZapletal13/XDXDXD.git /tmp/kontrola
cd /tmp/kontrola
sed -i "s/sed -i ''/sed -i/g" tls-matrix.sh
chmod +x gen-certs.sh run-test.sh tls-matrix.sh
./gen-certs.sh && ./run-test.sh
```

---

## Krok 9: Odevzdání

Zadání kontroluje odevzdávací repo `VoIP_Projekt` (postupná historie commitů, web, důkazy). Po přesunu commitů z privátního repozitáře zkontrolujte historii bez přepisování dat:

```sh
git log --format='%h %ad %cd %s' --date=short
```

---

## Časté chyby

| Příznak | Příčina | Řešení |
|---|---|---|
| `Password authentication is not supported` | zadáno heslo | zadat GitHub Personal Access Token |
| `Package 'asterisk' has no installation candidate` | image Debian | Dockerfile musí mít `FROM ubuntu:24.04` |
| `sed: can't read s/^method...` | `sed -i ''` z macOS na Linuxu | nahradit `sed -i ''` za `sed -i` |
| Kamailio: `unknown command has_totag` | chybí modul | `loadmodule "siputils.so"` |
| `tls support is disabled` | chybí `enable_tls=yes` | doplnit do `kamailio.cfg.tpl` |
| SIPp: `404 Not here` na BYE | chybí `Route` | fallback na trunk v konfiguraci |
| `cannot join network namespace of a non running container` | Kamailio spadlo | `docker compose logs kamailio` |
| `Could not resolve host` | výpadek sítě | opakovat, případně hotspot |
| `zsh: command not found: #` | vložen komentář | neškodné |