#!/bin/sh
# PET (S2): build and start the tak group on this host. Usage: up.sh <host>
#   1. the host's settings and the secrets (any missing secret is made);
#   2. the three tak.gov files the builds need, checked against the host's
#      settings and copied into $PET_BUILD_DIR (outside the repo), so the
#      build sees only those files;
#   3. the package folder, checked against its SHA256SUMS and its list;
#   4. both images built with no network (compose.yaml);
#   5. TAK's certificates from the demo CA (D85, 2; deploy/ca/
#      issue-tak-certs.sh) copied into the tak-certs volume, unless it
#      already holds exactly them (deploy/tak/certs-to-volume.sh); anything
#      else there (S2's test CA) is first saved to a tar in
#      $PET_SECRETS_DIR/tak/<host>/, except on the Mac (D89, b);
#   6. the group started; once TAK Server is healthy, the admin
#      certificate and each phone's registered (TAK's UserManager; the
#      phones in TAK's anonymous group; harmless if repeated).
# With --build-only, it stops after step 4 (the Mac kit's build-tak).
set -eu
. "$(dirname "$0")/lib.sh"
host=${1:?usage: up.sh <host> [--build-only]}
build_only=
[ "${2:-}" = --build-only ] && build_only=1 && export PET_FOR_BUILD=1
pet_load "$host"
# A build reads no secret, so --build-only makes none (the Mac kit).
[ -n "$build_only" ] || pet_secrets

echo "== the tak.gov files ($PET_TAK_DIR)"
mkdir -p "$PET_TAK_STAGE_DIR"
for k in CORE_DEB DB_DEB GPG_KEY; do
    eval "name=\$PET_TAK_$k sha=\$PET_TAK_${k}_SHA256"
    src=$PET_TAK_DIR/$name
    dst=$PET_TAK_STAGE_DIR/$name
    if [ -f "$dst" ] && [ "$(pet_sha256 "$dst")" = "$sha" ]; then
        echo "ok   $name (already copied)"
        continue
    fi
    [ -f "$src" ] || pet_die "missing $src"
    [ "$(pet_sha256 "$src")" = "$sha" ] || pet_die "$src does not match its SHA-256"
    cp "$src" "$dst.part"
    mv "$dst.part" "$dst"
    [ "$(pet_sha256 "$dst")" = "$sha" ] || pet_die "the copy of $name does not match"
    echo "ok   $name"
done

echo "== the package folder ($PET_TAK_PKG_DIR)"
pet_sha256_check "$PET_TAK_PKG_DIR" || pet_die "the package folder fails its SHA256SUMS"
cmp -s "$PET_TAK_PKG_DIR/packages-tak-db.list" "$PET_DEPLOY/tak/packages-tak-db.list" ||
    pet_die "the package folder was fetched for a different list"
echo "ok   every file matches its SHA256SUMS; fetched for this list"

echo "== build, with no network"
pet_compose build
if [ -n "$build_only" ]; then
    echo "ok   both images built; --build-only, so nothing is started"
    exit 0
fi

echo "== TAK's certificates, from the demo CA"
certs=$PET_SECRETS_DIR/tak/$host
[ -f "$certs/files/ca.pem" ] && [ -f "$certs/files/$PET_TAK_SERVER_CERT.jks" ] ||
    pet_die "no TAK certificates for $host in $certs: run deploy/ca/issue-tak-certs.sh $host on the PC"
# A set the volume held is saved beside the host's, unless the secrets
# folder is read-only there (the Mac, D89, b: PET_SAVE_REPLACED_CERTS=no).
saved=
[ "${PET_SAVE_REPLACED_CERTS:-yes}" = no ] || saved="-v $certs:/pet-saved"
pet_compose run --rm --no-deps -v "$certs/files:/pet-certs:ro" $saved -e PET_SAVE="${saved:+1}" \
    -v "$PET_DEPLOY/tak/certs-to-volume.sh:/pet/certs-to-volume.sh:ro" \
    --entrypoint bash takserver /pet/certs-to-volume.sh

echo "== start"
t0=$(date +%s)
pet_compose up -d
cid=$(pet_compose ps -q takserver)
# Longer under emulation (hosts/pc-arm64.env).
wait=${PET_TAK_UP_WAIT_MIN:-20}
i=0
until [ "$(docker inspect -f '{{.State.Health.Status}}' "$cid")" = healthy ]; do
    i=$((i + 1))
    if [ $i -gt $((wait * 6)) ]; then
        pet_die "TAK Server is not healthy after $wait minutes"
    fi
    sleep 10
done
echo "ok   TAK Server is up, $(( $(date +%s) - t0 )) s after the start"
pet_compose exec -T takserver java -jar utils/UserManager.jar certmod -A certs/files/admin.pem
echo "ok   admin certificate registered"
for p in "$certs"/phones/*.pem; do
    [ -f "$p" ] || continue
    n=$(basename "$p")
    pet_compose exec -T takserver java -jar utils/UserManager.jar certmod "certs/files/$n"
    echo "ok   ${n%.pem} registered (TAK's anonymous group)"
done
echo "ok   now run check.sh $host"
