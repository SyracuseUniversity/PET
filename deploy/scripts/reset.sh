#!/bin/sh
# PET (D71, 5; S3): bring the tak group on this host back to the starting
# data every host starts from, so a backup host can take over: TAK's
# schema in an empty cot database, TAK's user file with only the admin
# registered, no logs. TAK's certificates (the tak-certs volume) are kept,
# so a connection package made from them still works. Then up.sh and
# check.sh. Usage:
#   reset.sh <host>        lists what it would delete, and stops
#   reset.sh <host> --yes  deletes it, starts the group again, checks it
set -eu
. "$(dirname "$0")/lib.sh"
host=${1:?usage: reset.sh <host> [--yes]}
pet_load "$host"
pet_secrets

# The volumes' names: the host's compose project (lib.sh) and their keys.
p=$PET_COMPOSE_PROJECT
clear="${p}_tak-db-data ${p}_tak-state ${p}_tak-logs"

if [ "${2:-}" != --yes ]; then
    echo "reset.sh $host would stop the tak group and delete these volumes:"
    for v in $clear; do echo "  $v"; done
    echo "keeping ${p}_tak-certs (TAK's certificates);" \
        "then up.sh and check.sh."
    echo "To go ahead: reset.sh $host --yes"
    exit 2
fi

echo "== stop"
pet_compose down

echo "== delete the data"
for v in $clear; do
    if docker volume inspect "$v" >/dev/null 2>&1; then
        docker volume rm "$v" >/dev/null
        echo "ok   $v deleted"
    else
        echo "ok   $v (there was none)"
    fi
done

sh "$PET_DEPLOY/scripts/up.sh" "$host"
sh "$PET_DEPLOY/scripts/check.sh" "$host"
