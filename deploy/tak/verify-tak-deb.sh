#!/bin/bash
# PET (D74, D75): check one of tak.gov's packages and unpack it, inside a
# build stage. The package's SHA-256, the key file's SHA-256 and the key's
# fingerprint must be the recorded ones (deploy/hosts/<host>.env), and the
# package's debsig "origin" signature (_gpgorigin, over debian-binary,
# control.tar.* and data.tar.*, joined in that order) must be good with
# that key alone, as deb_policy.pol requires (Corrections 3.13). Only then
# is it unpacked with dpkg-deb -x; its install scripts, which expect
# systemd and sudo, are not run.
# Usage: verify-tak-deb.sh <deb> <sha256> <key> <key sha256> <fingerprint> <out>
set -euo pipefail
deb=$1 sha=$2 key=$3 keysha=$4 fpr=$5 out=$6

echo "$sha  $deb" | sha256sum -c --quiet -
echo "$keysha  $key" | sha256sum -c --quiet -

work=$(mktemp -d)
export GNUPGHOME=$work/gnupg
mkdir -m 700 "$GNUPGHOME"
gpg --batch --dearmor < "$key" > "$work/key.gpg"
got=$(gpg --batch --show-keys --with-colons "$work/key.gpg" | awk -F: '$1 == "fpr" {print $10; exit}')
if [ "$got" != "$fpr" ]; then
    echo "key fingerprint $got, expected $fpr" >&2
    exit 1
fi

mkdir "$work/ar"
(cd "$work/ar" && ar x "$deb")
members=$(ar t "$deb" | tr '\n' ' ')
case $members in
    "debian-binary control.tar."*" data.tar."*" _gpgorigin ") ;;
    *) echo "unexpected members in $deb: $members" >&2; exit 1 ;;
esac
(cd "$work/ar" && gpgv --keyring "$work/key.gpg" _gpgorigin \
    debian-binary control.tar.* data.tar.*)

mkdir -p "$out"
dpkg-deb -x "$deb" "$out"
rm -rf "$work"
echo "ok   $(basename "$deb"): SHA-256, key and signature good; unpacked"
