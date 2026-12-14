#!/bin/sh
# PET (D85, 2; D71, 3): one ATAK connection package per host, for one phone,
# made on this PC: the host's TAK Server (its address, the phone's TAK client
# certificate, a truststore with the demo CA only) and the plugin's gateway
# address and the demo CA (Corrections 3.25). NEVER the phone's gateway key:
# that is entered in the plugin's Settings from a QR code on this PC's
# screen (D85, a). Needs issue-tak-certs.sh <host> first. --legacy makes
# the .p12 files in TAK's legacy format, for Android 12 and older (TAK's
# makeCert.sh); the phone's Android version decides (D77, 3).
# The phone reaches the host at its bind address: on this PC 127.0.0.1,
# over adb reverse for 8089 and 5443 (D73, 3); on the Mac and the Pi their
# fixed address on the demo network, which their settings files hold once
# the travel router is set up (D72, 6). The package holds the phone's TAK
# key and its password, so it goes in $PET_SECRETS_DIR/packages/<host>/,
# outside the repo, and to its own phone only, over USB (adb push), never
# by email, chat or a shared drive; deleted from the phone's storage if
# ATAK leaves it; the twin the phone does not need deleted (D86). It is
# checked as it is made.
# Usage: make-connection-package.sh <host> [phone] [--legacy]
set -eu
. "$(dirname "$0")/../scripts/lib.sh"
target=${1:?usage: make-connection-package.sh <host> [phone] [--legacy]}
phone=phone1
legacy=
shift
for arg in "$@"; do
    case $arg in
        --legacy) legacy=--legacy ;;
        -*) pet_die "unknown option $arg" ;;
        *) phone=$arg ;;
    esac
done
case $phone in "" | *[!A-Za-z0-9_-]*) pet_die "bad phone name: $phone" ;; esac
pet_load pc
pet_secrets PET_TAK_PHONE_P12_PASSWORD >/dev/null
ca=$PET_SECRETS_DIR/ca/ca.pem
[ -f "$ca" ] || pet_die "no demo CA in $PET_SECRETS_DIR/ca: run deploy/ca/make-ca.sh first"
pet_load "$target"
certs=$PET_SECRETS_DIR/tak/$target
suffix=${legacy:+-legacy}
truststore=$certs/phones/truststore-demo-ca$suffix.p12
client=$certs/phones/$phone$suffix.p12
for f in "$truststore" "$client" "$PET_SECRETS_DIR/tls/$target/server.pem"; do
    [ -f "$f" ] || pet_die "missing $f: run issue-server-cert.sh and issue-tak-certs.sh $target $phone first"
done
# The address the phone uses must be one the host's server certificate names.
openssl x509 -in "$PET_SECRETS_DIR/tls/$target/server.pem" -noout -checkip "$PET_BIND_ADDR" |
    grep -q 'does match' || pet_die "the server certificate for $target does not name $PET_BIND_ADDR"
out=$PET_SECRETS_DIR/packages/$target/PET-$target-$phone$suffix.zip
python3 -I "$PET_DEPLOY/ca/connection_package.py" build --host "$target" --phone "$phone" \
    --address "$PET_BIND_ADDR" --tak-port "$PET_TAK_STREAM_PORT" --gateway-port "$PET_GATEWAY_PORT" \
    --ca "$ca" --truststore "$truststore" --client "$client" \
    --password-env PET_TAK_PHONE_P12_PASSWORD --out "$out" $legacy
python3 -I "$PET_DEPLOY/ca/connection_package.py" check --package "$out" \
    --address "$PET_BIND_ADDR" --tak-port "$PET_TAK_STREAM_PORT" --gateway-port "$PET_GATEWAY_PORT" \
    --ca "$ca" --password-env PET_TAK_PHONE_P12_PASSWORD $legacy
echo "PET: $out ($(pet_sha256 "$out"))"
