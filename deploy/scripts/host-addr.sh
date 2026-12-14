#!/bin/sh
# PET (D88, b): a host's addresses as lib.sh loads them, for the Mac kit's
# up step: "<PET_BIND_ADDR> <PET_PUBLISH_ADDR> <PET_TAK_SERVER_CERT>", or
# lib.sh's refusal and exit 1 (no address, a wildcard, or a host settings
# file that sets anything but the three address names).
# Usage: host-addr.sh <host>
set -eu
. "$(dirname "$0")/lib.sh"
pet_load "${1:?usage: host-addr.sh <host>}"
echo "$PET_BIND_ADDR $PET_PUBLISH_ADDR $PET_TAK_SERVER_CERT"
