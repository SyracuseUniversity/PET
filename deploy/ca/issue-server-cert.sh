#!/bin/sh
# PET (S5; D72, 6): issue a server certificate from the demo CA for one
# host's addresses: its settings file's PET_CERT_IPS and PET_CERT_DNS.
# Runs on this PC, where the CA is (make-ca.sh). Rerun whenever a host's
# addresses change: the phone trusts the CA, so a new server certificate
# does not touch the phone. Writes this PC's $PET_SECRETS_DIR/tls/<host>/
# server.pem and server.key (RSA 2048, not encrypted: gunicorn reads it at
# its start); a previous pair is kept beside them, renamed with its time.
# For the Pi and the Mac, the pair goes to them with the CA's certificate
# (S7). Usage: issue-server-cert.sh <host>
set -eu
. "$(dirname "$0")/../scripts/lib.sh"
target=${1:?usage: issue-server-cert.sh <host>}
pet_load pc
pet_secrets >/dev/null
ca=$PET_SECRETS_DIR/ca
out=$PET_SECRETS_DIR/tls/$target
[ -f "$ca/ca.key" ] && [ -f "$ca/ca.pem" ] ||
    pet_die "no demo CA in $ca: run deploy/ca/make-ca.sh first"
# Then the target's own addresses (pet_load refuses an empty bind address).
pet_load "$target"
san=
for i in $(echo "$PET_CERT_IPS" | tr ',' ' '); do san="${san:+$san, }IP:$i"; done
for n in $(echo "${PET_CERT_DNS:-}" | tr ',' ' '); do san="${san:+$san, }DNS:$n"; done
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/srv.cnf" <<EOF
[req]
distinguished_name = dn
prompt = no
[dn]
O = PET demonstration
CN = PET $target $PET_TAK_SERVER_CERT
[srv]
basicConstraints = critical, CA:FALSE
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = $san
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid
EOF
mkdir -p "$out"
if [ -e "$out/server.pem" ] || [ -e "$out/server.key" ]; then
    t=$(date -u +%Y%m%dT%H%M%SZ)
    mv "$out/server.pem" "$out/server-$t.pem"
    mv "$out/server.key" "$out/server-$t.key"
    echo "PET: the previous pair kept as $out/server-$t.*"
fi
(
    umask 077
    openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 \
        -out "$out/server.key"
    openssl req -new -key "$out/server.key" -config "$tmp/srv.cnf" \
        -out "$tmp/server.csr"
    openssl x509 -req -in "$tmp/server.csr" -CA "$ca/ca.pem" \
        -CAkey "$ca/ca.key" -passin env:PET_CA_KEY_PASSPHRASE \
        -set_serial "0x$(openssl rand -hex 16)" -days 397 -sha256 \
        -extfile "$tmp/srv.cnf" -extensions srv -out "$out/server.pem"
)
openssl verify -CAfile "$ca/ca.pem" "$out/server.pem"
echo "PET: the server certificate for $target, in $out:"
openssl x509 -in "$out/server.pem" -noout -subject -issuer -dates \
    -ext subjectAltName -fingerprint -sha256
