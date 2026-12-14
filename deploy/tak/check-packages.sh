#!/bin/sh
# PET (D75, 4): after the install in the tak-db build, the packages that are
# new or changed since the base image must be exactly the approved list for
# this architecture, at its versions, and the only packages that left are
# the old versions of ones the list updates. Otherwise the build fails.
# Usage: check-packages.sh <arch> <list> <dpkg list taken before the install>
set -eu
arch=$1 list=$2 before=$3
t=$(mktemp -d)

installed() {
    dpkg-query -W -f='${db:Status-Abbrev}|${Package}:${Architecture} ${Version}\n' |
        awk -F'|' '$1 ~ /^ii/ {print $2}' | LC_ALL=C sort
}
installed > "$t/after"
LC_ALL=C sort "$before" > "$t/before"
LC_ALL=C comm -13 "$t/before" "$t/after" > "$t/added"
LC_ALL=C comm -23 "$t/before" "$t/after" | cut -d' ' -f1 > "$t/left"
awk -F'\t' -v a="$arch" '!/^#/ && $1 == a {print $4 ":" $6 " " $5}' "$list" |
    LC_ALL=C sort > "$t/expected"

if ! cmp -s "$t/added" "$t/expected"; then
    echo "the installed set differs from the approved list:" >&2
    diff "$t/expected" "$t/added" >&2 || true
    exit 1
fi
cut -d' ' -f1 "$t/expected" > "$t/names"
if grep -vxF -f "$t/names" "$t/left" >&2; then
    echo "packages above left the image without being in the list" >&2
    exit 1
fi
echo "ok   $(wc -l < "$t/expected" | tr -d ' ') packages added or updated, exactly the approved list for $arch; $(wc -l < "$t/left" | tr -d ' ') old versions replaced"
rm -rf "$t"
