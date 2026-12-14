#!/bin/sh
# PET (S5; D71, 3; D72, 4 and 6): make the demo CA, once, on this PC. Its
# key (RSA 3072, encrypted with the secrets file's PET_CA_KEY_PASSPHRASE)
# and its certificate go in this PC's $PET_SECRETS_DIR/ca, outside the
# repo, and never in git or any shared copy. Phones get only the
# certificate, from the connection package (S7); hosts get it with their
# server certificate (issue-server-cert.sh). Refuses to run if a CA is
# already there: a new CA means every phone must trust it again.
# D111: PET_CA_CN names a key set's own CA (make_key_set.py).
# Usage: make-ca.sh   (inside Linux: here, wsl -d Ubuntu -u darre -- sh ...)
set -eu
. "$(dirname "$0")/../scripts/lib.sh"
pet_load pc
pet_secrets PET_CA_KEY_PASSPHRASE
d=$PET_SECRETS_DIR/ca
if [ -e "$d/ca.key" ] || [ -e "$d/ca.pem" ]; then
    pet_die "a CA is already in $d: not replacing it"
fi
mkdir -p "$d"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/ca.cnf" <<EOF
[req]
distinguished_name = dn
prompt = no
[dn]
O = PET demonstration
CN = ${PET_CA_CN:-PET demo CA} $(date -u +%Y-%m-%d)
[ca]
basicConstraints = critical, CA:TRUE, pathlen:0
keyUsage = critical, keyCertSign, cRLSign
subjectKeyIdentifier = hash
EOF
(
    umask 077
    openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 \
        -aes-256-cbc -pass env:PET_CA_KEY_PASSPHRASE -out "$d/ca.key"
    openssl req -x509 -new -key "$d/ca.key" -passin env:PET_CA_KEY_PASSPHRASE \
        -config "$tmp/ca.cnf" -extensions ca -sha256 -days 1095 \
        -out "$d/ca.pem"
)
echo "PET: the demo CA, in $d:"
openssl x509 -in "$d/ca.pem" -noout -subject -dates -fingerprint -sha256
