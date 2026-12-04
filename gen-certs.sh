#!/bin/sh
set -e
mkdir -p certs && cd certs
openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.crt -days 365 -subj "/CN=voip-lab-ca"
gen() {
  n=$1; ip=$2
  openssl req -newkey rsa:2048 -nodes -keyout $n.key -out $n.csr -subj "/CN=$n"
  echo "subjectAltName=DNS:$n,DNS:localhost,IP:$ip" > $n.ext
  openssl x509 -req -in $n.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
    -out $n.crt -days 365 -extfile $n.ext
}
gen kamailio 172.20.0.10
gen asterisk 172.20.0.20
gen client 127.0.0.1
chmod 644 *.key
