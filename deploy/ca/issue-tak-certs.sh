#!/bin/sh
# PET (D85, 2): TAK Server's certificates from the demo CA, for one host,
# in place of TAK's own test CA (S2). Runs on this PC, where the CA is
# (make-ca.sh), after issue-server-cert.sh <host>: TAK uses the same server
# certificate as the gateway, for the same addresses. Writes this PC's
# $PET_SECRETS_DIR/tak/<host>/ (outside the repo):
#   files/    what up.sh copies into the tak-certs volume, TAK's names and
#             TAK's default store password (atakatak, inside the container
#             only): <address>.jks (the server's key and certificate),
#             truststore-root.jks and fed-truststore.jks (the demo CA only),
#             ca.pem, and admin.pem and admin.p12 for TAK's admin (up.sh's
#             UserManager, check.sh). No CA key goes in the volume.
#   phones/   each phone's TAK client certificate, for its connection
#             package (make-connection-package.sh): <phone>.pem and .key,
#             <phone>.p12 and <phone>-legacy.p12 (TAK's two formats: the
#             legacy one for Android 12 and older, TAK's makeCert.sh says),
#             and truststore-demo-ca.p12 and its -legacy twin. The phones'
#             .p12 password is the secrets file's PET_TAK_PHONE_P12_PASSWORD.
# Client certificates: RSA 2048, clientAuth, 397 days, as TAK's own client
# profile (certs/config.cfg). The Java keystores and the .p12 files are made
# as TAK's makeCert.sh makes them, with openssl and keytool in a one-off
# takserver container with no network. A previous set is kept beside the
# new one, renamed with its time.
# Usage: issue-tak-certs.sh <host> [phone ...]   (default phone: phone1)
#        issue-tak-certs.sh <host> --no-phones  (the stores and admin only)
set -eu
. "$(dirname "$0")/../scripts/lib.sh"
target=${1:?usage: issue-tak-certs.sh <host> [phone ...] | <host> --no-phones}
shift
# D115, 2, d: --no-phones makes the host's stores and admin only; a key
# set's other host shares its existing device certificates (make_key_set.py
# add-host copies them in).
if [ "${1:-}" = --no-phones ]; then phones=; else phones=${*:-phone1}; fi
pet_load pc
pet_secrets PET_TAK_PHONE_P12_PASSWORD >/dev/null
# The stores are the same on every architecture: made in this PC's image.
img=pet/takserver:$PET_TAK_VERSION-$PET_ARCH
ca=$PET_SECRETS_DIR/ca
[ -f "$ca/ca.key" ] && [ -f "$ca/ca.pem" ] ||
    pet_die "no demo CA in $ca: run deploy/ca/make-ca.sh first"
pet_load "$target"
srv=$PET_SECRETS_DIR/tls/$target
[ -f "$srv/server.pem" ] && [ -f "$srv/server.key" ] ||
    pet_die "no server certificate for $target: run deploy/ca/issue-server-cert.sh $target first"
openssl verify -CAfile "$ca/ca.pem" "$srv/server.pem" >/dev/null ||
    pet_die "$srv/server.pem is not from the demo CA"
for p in $phones; do
    case $p in "" | *[!A-Za-z0-9_-]*) pet_die "bad phone name: $p" ;; esac
done

out=$PET_SECRETS_DIR/tak/$target
if [ -e "$out" ]; then
    t=$(date -u +%Y%m%dT%H%M%SZ)
    mv "$out" "$out-$t"
    echo "PET: the previous set kept as $out-$t"
fi
mkdir -p "$out/files" "$out/phones"
chmod 700 "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/client.cnf" <<EOF
[req]
distinguished_name = dn
prompt = no
[dn]
O = PET demonstration
CN = \$ENV::PET_CN
[client]
basicConstraints = critical, CA:FALSE
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = critical, clientAuth
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid
EOF
client() { # name, folder
    (
        umask 077
        openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out "$2/$1.key"
        PET_CN=$1 openssl req -new -key "$2/$1.key" -config "$tmp/client.cnf" -out "$tmp/$1.csr"
        PET_CN=$1 openssl x509 -req -in "$tmp/$1.csr" -CA "$ca/ca.pem" -CAkey "$ca/ca.key" \
            -passin env:PET_CA_KEY_PASSPHRASE -set_serial "0x$(openssl rand -hex 16)" \
            -days 397 -sha256 -extfile "$tmp/client.cnf" -extensions client -out "$2/$1.pem"
    )
    openssl verify -CAfile "$ca/ca.pem" "$2/$1.pem" >/dev/null
}
client admin "$out/files"
for p in $phones; do
    client "$p" "$out/phones"
    cp "$out/phones/$p.pem" "$out/files/$p.pem" # the certificate only: up.sh registers it
done
cp "$ca/ca.pem" "$out/files/ca.pem"
(umask 077 && cp "$srv/server.pem" "$tmp/server.pem" && cp "$srv/server.key" "$tmp/server.key")

# The stores, in the takserver image (its openssl has the legacy provider,
# and keytool), as TAK's makeCert.sh: a .p12 encrypted with AES-256 and no
# MAC, then keytool adds the MAC; -legacy for Android 12 and older.
docker run --rm --network none --user "$(id -u):$(id -g)" -e HOME=/tmp \
    -v "$out:/out" -v "$tmp:/in:ro" -e PHONES="$phones" \
    -e PW="$PET_TAK_PHONE_P12_PASSWORD" -e CERT="$PET_TAK_SERVER_CERT" \
    --entrypoint bash "$img" -c '
set -euo pipefail
umask 077
f=/out/files
p=/out/phones
modern() { # pem, key, alias, password, out
    openssl pkcs12 -export -keypbe AES-256-CBC -certpbe AES-256-CBC -nomac \
        -in "$1" -inkey "$2" -name "$3" -passout "pass:$4" -out /tmp/t.p12
    keytool -importkeystore -noprompt -srckeystore /tmp/t.p12 -srcstoretype PKCS12 \
        -srcstorepass "$4" -destkeystore "$5" -deststoretype PKCS12 \
        -deststorepass "$4" -destkeypass "$4" -alias "$3" >/dev/null
    rm -f /tmp/t.p12
}
legacy() { # pem, key, alias, password, out
    openssl pkcs12 -provider legacy -provider default -legacy -export \
        -in "$1" -inkey "$2" -name "$3" -passout "pass:$4" -out "$5"
}
# the server: its key and certificate, then the JKS TAK reads
modern /in/server.pem /in/server.key "$CERT" atakatak /tmp/server.p12
keytool -importkeystore -noprompt -srckeystore /tmp/server.p12 -srcstoretype PKCS12 \
    -srcstorepass atakatak -destkeystore "$f/$CERT.jks" -deststoretype JKS \
    -deststorepass atakatak -destkeypass atakatak -alias "$CERT" >/dev/null
for ts in truststore-root.jks fed-truststore.jks; do
    keytool -importcert -noprompt -trustcacerts -alias pet-demo-ca -file "$f/ca.pem" \
        -keystore "$f/$ts" -storetype JKS -storepass atakatak >/dev/null
done
modern "$f/admin.pem" "$f/admin.key" admin atakatak "$f/admin.p12"
rm -f "$f/admin.key"
# the phones: a truststore with the demo CA only, and each phone in both formats
keytool -importcert -noprompt -trustcacerts -alias pet-demo-ca -file "$f/ca.pem" \
    -keystore "$p/truststore-demo-ca.p12" -storetype PKCS12 -storepass "$PW" >/dev/null
# Not used by the D111 key sets: openssl writes this certificate-only .p12
# (no apostrophe in this comment: the script runs inside single quotes;
# D115 found one here ending them early, Corrections 3.62)
# without the mark keytool adds that the certificate is trusted, and on
# Android 11 ATAK found no trusted certificate in it ("Truststore invalid";
# Corrections 3.57), while it reads the current format above.
openssl pkcs12 -provider legacy -provider default -legacy -export -nokeys \
    -in "$f/ca.pem" -name pet-demo-ca -passout "pass:$PW" -out "$p/truststore-demo-ca-legacy.p12"
for ph in $PHONES; do
    modern "$p/$ph.pem" "$p/$ph.key" "$ph" "$PW" "$p/$ph.p12"
    legacy "$p/$ph.pem" "$p/$ph.key" "$ph" "$PW" "$p/$ph-legacy.p12"
done
chmod 644 "$f"/*
ls -l "$f" "$p"'
echo "PET: TAK's certificates for $target, from the demo CA, in $out"
openssl x509 -in "$out/files/admin.pem" -noout -subject -issuer -enddate
for p in $phones; do
    openssl x509 -in "$out/phones/$p.pem" -noout -subject -issuer -enddate -fingerprint -sha256
done
