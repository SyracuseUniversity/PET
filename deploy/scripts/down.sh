#!/bin/sh
# PET (S2): stop and remove the tak group's containers on this host. Its
# volumes (the database, TAK's certificates, user file and logs) are kept;
# reset.sh (S3) is what clears them. Usage: down.sh <host>
set -eu
. "$(dirname "$0")/lib.sh"
pet_load "${1:?usage: down.sh <host>}"
pet_secrets
pet_compose down
