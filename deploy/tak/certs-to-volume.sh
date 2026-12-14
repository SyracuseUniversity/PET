#!/bin/bash
# PET (S2; D85, 2; D89, b): run by up.sh in a one-off takserver container.
# TAK's certificates from /pet-certs (the host's set, mounted read-only) into
# the tak-certs volume (certs/files), unless it already holds exactly them.
# A different set already there is first saved to /pet-saved as
# replaced-<time>.tar when PET_SAVE is set (this PC, where S2's test set was
# kept that way). Where the secrets folder is read-only (the Mac, D89, b) it
# is not saved: this PC keeps every set it issued (issue-tak-certs.sh).
set -euo pipefail
cd /opt/tak/certs/files
same=1
for f in /pet-certs/*; do cmp -s "$f" "$(basename "$f")" || same=0; done
[ "$(ls -A | wc -l)" = "$(ls -A /pet-certs | wc -l)" ] || same=0
if [ $same = 1 ]; then echo "ok   the tak-certs volume holds them"; exit 0; fi
if [ -n "$(ls -A)" ]; then
    if [ -n "${PET_SAVE:-}" ]; then
        t=$(date -u +%Y%m%dT%H%M%SZ)
        tar -cf "/pet-saved/replaced-$t.tar" .
        echo "ok   the certificates the volume held saved as replaced-$t.tar"
    else
        echo "ok   the certificates the volume held not saved here: the PC keeps every set it issued"
    fi
    find . -mindepth 1 -delete
fi
cp /pet-certs/* .
echo "ok   copied: $(ls | tr "\n" " ")"
