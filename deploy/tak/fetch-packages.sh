#!/bin/sh
# PET (D76, 4): fetch, once and on this PC only, the package files the
# tak-db image adds (packages-tak-db.list), into an empty folder laid out as
# a partial copy of each repository, with the signed indexes apt checks:
#   debian/           Debian's snapshot 20261010T000000Z (bookworm,
#                     bookworm-updates)
#   debian-security/  its security snapshot (bookworm-security)
#   pgdg/             pgdg's archive (bookworm-pgdg-archive)
# Every InRelease is checked with the key the pinned postgres image trusts,
# every index against its InRelease, every list entry against its index,
# and every file against the list's size and SHA-256. SHA256SUMS covers the
# folder; the Mac and the Pi get the folder in their kits and check that.
# Usage: fetch-packages.sh <empty folder>
# Needs: curl, gpgv, sha256sum, python3, docker.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
LIST=$here/packages-tak-db.list
OUT=${1:?usage: fetch-packages.sh <empty folder>}
SNAP=20261010T000000Z
PG_IMAGE=postgres@sha256:882236b897e39051d2368c5ccc6cda944904723506b2dfc97f2a8f5bc9afa382

mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
if [ -n "$(ls -A "$OUT")" ]; then
    echo "$OUT is not empty" >&2
    exit 1
fi
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

base_of() {
    case $1 in
        debian) echo "http://snapshot.debian.org/archive/debian/$SNAP" ;;
        debian-security) echo "http://snapshot.debian.org/archive/debian-security/$SNAP" ;;
        pgdg) echo "https://apt-archive.postgresql.org/pub/repos/apt" ;;
        *) echo "unknown repository $1" >&2; return 1 ;;
    esac
}

# Fetch $1 (a path under a repository's base, + encoded) to $2. Redirects
# are followed only within the same host (snapshot.debian.org sends each
# file to /file/<hash>/...).
fetch() {
    url=$1
    host=${url#*://}; host=${host%%/*}
    eff=$(curl -sSL --fail --retry 3 --max-redirs 3 -o "$2" \
        -w '%{url_effective}' "$(printf '%s' "$url" | sed 's/+/%2B/g')")
    ehost=${eff#*://}; ehost=${ehost%%/*}
    if [ "$ehost" != "$host" ]; then
        echo "redirected off $host to $ehost: $url" >&2
        return 1
    fi
}

echo "== the keys the pinned postgres image trusts"
c=$(docker create --platform linux/amd64 "$PG_IMAGE")
docker cp -q "$c:/usr/share/keyrings/debian-archive-keyring.gpg" "$TMP/debian.gpg"
docker cp -q "$c:/usr/local/share/keyrings/postgres.gpg.asc" "$TMP/pgdg.asc"
docker rm -f -v "$c" >/dev/null
python3 -I - "$TMP/pgdg.asc" "$TMP/pgdg.gpg" <<'EOF'
import base64, sys
lines = open(sys.argv[1]).read().splitlines()
body = lines[lines.index("") + 1:]
body = [l for l in body if not l.startswith(("=", "-----"))]
open(sys.argv[2], "wb").write(base64.b64decode("".join(body)))
EOF

echo "== the signed indexes"
for spec in "debian bookworm debian.gpg xz" "debian bookworm-updates debian.gpg xz" \
            "debian-security bookworm-security debian.gpg xz" \
            "pgdg bookworm-pgdg-archive pgdg.gpg bz2"; do
    set -- $spec
    repo=$1 suite=$2 key=$3 comp=$4
    d=$OUT/$repo/dists/$suite
    mkdir -p "$d"
    fetch "$(base_of "$repo")/dists/$suite/InRelease" "$d/InRelease"
    gpgv --keyring "$TMP/$key" "$d/InRelease" 2>"$TMP/gpgv.out" || {
        cat "$TMP/gpgv.out" >&2; echo "BAD signature: $repo $suite" >&2; exit 1; }
    for arch in amd64 arm64; do
        rel=main/binary-$arch/Packages.$comp
        mkdir -p "$d/main/binary-$arch"
        fetch "$(base_of "$repo")/dists/$suite/$rel" "$d/$rel"
        want=$(awk -v f="$rel" '/^SHA256:/ {s=1; next} /^[^ ]/ {s=0}
                                s && $3 == f {print $1}' "$d/InRelease")
        got=$(sha256sum "$d/$rel" | cut -d' ' -f1)
        if [ -z "$want" ] || [ "$want" != "$got" ]; then
            echo "index does not match InRelease: $repo $suite $rel" >&2
            exit 1
        fi
    done
    echo "ok   $repo $suite: signature good; amd64 and arm64 indexes match"
done

echo "== every list entry is in its signed index"
python3 -I - "$OUT" "$LIST" <<'EOF'
import bz2, lzma, re, sys
out, lst = sys.argv[1], sys.argv[2]
cache = {}
def index(repo, suite, arch):
    key = (repo, suite, arch)
    if key not in cache:
        comp = "bz2" if repo == "pgdg" else "xz"
        p = f"{out}/{repo}/dists/{suite}/main/binary-{arch}/Packages.{comp}"
        raw = open(p, "rb").read()
        text = (bz2.decompress(raw) if comp == "bz2" else lzma.decompress(raw)).decode()
        entries = set()
        for block in text.split("\n\n"):
            f = dict(re.findall(r"^([A-Za-z0-9-]+): (.*)$", block, re.M))
            if "Package" in f:
                entries.add((f["Package"], f["Version"], f["Architecture"],
                             f["Filename"], f["Size"], f["SHA256"]))
        cache[key] = entries
    return cache[key]
n = 0
for line in open(lst):
    if line.startswith("#") or not line.strip():
        continue
    arch, repo, suite, pkg, ver, debarch, fn, size, sha = line.rstrip("\n").split("\t")
    if (pkg, ver, debarch, fn, size, sha) not in index(repo, suite, arch):
        sys.exit(f"not in the signed index: {arch} {repo} {suite} {pkg} {ver}")
    n += 1
print(f"ok   {n} entries")
EOF

echo "== the files"
grep -v '^#' "$LIST" | awk -F'\t' 'NF {print $2 "\t" $7 "\t" $8 "\t" $9}' | sort -u |
while IFS='	' read -r repo fn size sha; do
    dest=$OUT/$repo/$fn
    mkdir -p "$(dirname "$dest")"
    fetch "$(base_of "$repo")/$fn" "$dest"
    got=$(sha256sum "$dest" | cut -d' ' -f1)
    gotsize=$(wc -c < "$dest" | tr -d ' ')
    if [ "$got" != "$sha" ] || [ "$gotsize" != "$size" ]; then
        echo "MISMATCH $repo/$fn" >&2
        exit 1
    fi
done
nfiles=$(find "$OUT" -name '*.deb' | wc -l | tr -d ' ')
echo "ok   $nfiles package files, each matching the list's size and SHA-256"

cp "$LIST" "$OUT/packages-tak-db.list"
cat > "$OUT/README.txt" <<EOF
PET: the package files the tak-db image adds (D76, 4), fetched once by
deploy/tak/fetch-packages.sh on $(date -u '+%Y-%m-%d %H:%M UTC'), with the
signed indexes apt checks them against. Open-source packages from
Debian's snapshot $SNAP and pgdg's archive. Check the folder with
SHA256SUMS before a build: sha256sum -c SHA256SUMS (on a Mac:
shasum -a 256 -c SHA256SUMS).
EOF
(cd "$OUT" && find . -type f ! -name SHA256SUMS | LC_ALL=C sort |
    sed 's#^\./##' | xargs sha256sum > SHA256SUMS)
echo "ok   SHA256SUMS: $(wc -l < "$OUT/SHA256SUMS" | tr -d ' ') files, $(du -sh "$OUT" | cut -f1)"
