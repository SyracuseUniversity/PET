#!/bin/sh
# PET (D74, 2; D76, 4; D81; D84; D86; D103): assemble the Mac kit on this
# PC, in a new folder outside the repo. Nothing is sent: from D111 the kit
# goes to the teammates inside Mac+Android_Bluestack.zip
# (make_package_zip.py), through the user. It carries both chips' files and images; pet-mac.sh picks by
# uname -m (D103, b).
#   <out>/PET-mac-kit/
#     pet-mac.sh, README.txt     the kit's script and its instructions
#     files/                     the Mac kit's files for Apple silicon and
#                                Intel, checked by SHA-256 (PET-workspace\
#                                downloads\PET_mackit_downloads, D81; D84;
#                                D103, b; D118)
#     tak-packages/              the TAK database image's package folder,
#                                amd64 and arm64 (PET-workspace\downloads\
#                                PET_tak_packages, D76, 4; D118)
#     images/                    the two TAK base images, saved from this
#                                PC's Docker by tag with their whole
#                                multi-platform index (the digest the
#                                Dockerfiles pin), and images.txt; each
#                                must hold amd64 and arm64. Saved with
#                                --platform, or by digest, a file held no
#                                index or no name, and loaded it did not
#                                resolve by the pinned digest (3.29); and
#                                the ledger images, pet/chain and
#                                pet/gateway, arm64 and amd64, built on
#                                this PC from the commit mac.env's
#                                PET_LEDGER_TAG names, saved by tag, and
#                                ledger-images.txt with each one's manifest
#                                digest for its platform (S7; D88, a; the
#                                Mac builds no ledger image, D75, 4)
#     deploy/                    the repo's deploy scripts the Mac runs
#                                (not ca/: the demo CA stays on this PC;
#                                not ledger/test/ nor deploy's README: no
#                                tests or docs, D102, 3)
#     SHA256SUMS                 every file above
# It refuses, before copying anything, a chain image that lacks the
# contract artifact ledger.sh copies (D93, 3).
# No secret, no tak.gov file, no certificate and no address (D74, 2; D88,
# b): the Mac makes its own database passwords, uses its own tak.gov
# download, and gets the rest by USB at the meeting, into ~/pet-secrets
# (D87, 2): hosts/mac.env (its address), its server certificate and key,
# TAK's stores, the demo CA's certificate and the phones' gateway keys.
# D105: --refresh <folder holding PET-mac-kit> brings an existing kit's
# own scripts up to this checkout (pet-mac.sh, its README, deploy/) and
# makes its SHA256SUMS again; files/, images/ and tak-packages/ are kept,
# after the whole kit has passed its old SHA256SUMS, and only if its
# ledger images are mac.env's PET_LEDGER_TAG. It prints each file whose
# SHA-256 changed. For a script fix after the kit was made: the same kit
# as a new build would give, without a second 2.4 GB copy on disk.
# Usage, inside Linux on this PC: make-mac-kit.sh <new folder>
#                             or: make-mac-kit.sh --refresh <folder>
set -eu
. "$(dirname "$0")/../scripts/lib.sh"

copy_scripts() { # the kit's own scripts and README, from this checkout
    cp "$PET_DEPLOY/mackit/pet-mac.sh" "$kit/pet-mac.sh"
    cp "$PET_DEPLOY/mackit/README-for-the-Mac.txt" "$kit/README.txt"
    mkdir -p "$kit/deploy/hosts"
    cp -r "$PET_DEPLOY/scripts" "$PET_DEPLOY/tak" "$PET_DEPLOY/ledger" "$kit/deploy/"
    rm -r "$kit/deploy/ledger/test"
    # D111: no Sepolia record in the kit; its demonstration is the local chain.
    rm -f "$kit/deploy/ledger/sepolia-deployment.json" "$kit/deploy/ledger/sepolia-deployment-receipt.json"
    cp "$PET_DEPLOY/base-images.txt" "$kit/deploy/"
    cp "$PET_DEPLOY/hosts/mac.env" "$PET_DEPLOY/hosts/secrets.env.example" "$kit/deploy/hosts/"
}

make_sums() { # every file but this one, the source folders' own SHA256SUMS
    # among them (files/, tak-packages/; Corrections 3.31)
    (cd "$kit" && find . -type f ! -path ./SHA256SUMS | sed 's#^\./##' | LC_ALL=C sort |
        while read -r f; do sha256sum "$f"; done > SHA256SUMS)
    pet_sha256_check "$kit" || pet_die "the kit fails its own SHA256SUMS"
}

if [ "${1:-}" = --refresh ]; then
    kit=${2:?usage: make-mac-kit.sh --refresh <folder holding PET-mac-kit>}/PET-mac-kit
    [ -f "$kit/SHA256SUMS" ] && [ -f "$kit/pet-mac.sh" ] && [ -d "$kit/deploy" ] ||
        pet_die "$kit is not a Mac kit"
    echo "== the kit against its own SHA256SUMS, before anything changes"
    pet_sha256_check "$kit" || pet_die "$kit fails its SHA256SUMS: make a new kit instead"
    echo "ok   $(grep -c . "$kit/SHA256SUMS") files"
    tag=$(sed -n 's/^PET_LEDGER_TAG=//p' "$PET_DEPLOY/hosts/mac.env")
    for arch in arm64 amd64; do
        grep -q "^pet/chain:$tag-$arch " "$kit/images/ledger-images.txt" ||
            pet_die "the kit's ledger images are not mac.env's PET_LEDGER_TAG $tag ($arch): make a new kit"
    done
    echo "ok   its ledger images are mac.env's PET_LEDGER_TAG ($tag), both chips"
    old=$(mktemp)
    cp "$kit/SHA256SUMS" "$old"
    rm -r "$kit/deploy"
    copy_scripts
    make_sums
    echo "== what changed (SHA-256)"
    diff "$old" "$kit/SHA256SUMS" | sed -n 's/^> [0-9a-f]*  /changed or new: /p; s/^< [0-9a-f]*  /was: /p'
    rm -f "$old"
    echo "ok   $(grep -c . "$kit/SHA256SUMS") files, $(du -sh "$kit" | cut -f1); SHA256SUMS itself: $(pet_sha256 "$kit/SHA256SUMS")"
    echo "PET: the Mac kit in $kit refreshed (not sent: D102, 3)"
    exit 0
fi

out=${1:?usage: make-mac-kit.sh <new folder> | --refresh <folder>}
[ -e "$out" ] && pet_die "$out exists: give a new folder"
pet_load pc
downloads=${PET_MACKIT_DOWNLOADS:-/mnt/c/atak-civ-sdk/PET-workspace/downloads/PET_mackit_downloads}
kit=$out/PET-mac-kit

echo "== the sources, each against its SHA256SUMS"
pet_sha256_check "$downloads" || pet_die "$downloads fails its SHA256SUMS"
echo "ok   $downloads"
pet_sha256_check "$PET_TAK_PKG_DIR" || pet_die "$PET_TAK_PKG_DIR fails its SHA256SUMS"
echo "ok   $PET_TAK_PKG_DIR"

echo "== the chain image has the artifact ledger.sh copies (D93, 3)"
tag=$(sed -n 's/^PET_LEDGER_TAG=//p' "$PET_DEPLOY/hosts/mac.env")
[ -n "$tag" ] || pet_die "no PET_LEDGER_TAG in mac.env"
# ledger.sh up copies the contract's artifact (its ABI, for the gateway)
# out of the chain image: an image built before the contract was renamed
# (D92) lacks it, and would fail at up on the Mac. The path is read from
# ledger.sh, so the two cannot disagree, and the file is taken out of the
# image without running it (docker create and cp), before anything is
# copied, so a stale PET_LEDGER_TAG leaves no kit behind.
art=$(grep -o 'artifacts/contracts/[A-Za-z0-9_]*\.sol/[A-Za-z0-9_]*\.json' \
    "$PET_DEPLOY/scripts/ledger.sh" | LC_ALL=C sort -u)
n=$(printf '%s\n' "$art" | grep -c .) || n=0
[ "$n" = 1 ] || pet_die "ledger.sh names $n contract artifacts, not one"
cname=$(basename "$art" .json)
for arch in arm64 amd64; do
    ref=pet/chain:$tag-$arch
    cid=$(docker create --platform "linux/$arch" "$ref") ||
        pet_die "$ref is not in this PC's Docker: build it" \
            "(PET_LEDGER_TAG=$tag ledger.sh pc-arm64 build, or pc for amd64)"
    got=$(docker cp "$cid:/app/$art" - 2>/dev/null | tar -xO 2>/dev/null) ||
        got=
    docker rm -f -v "$cid" >/dev/null
    printf '%s' "$got" | grep -q "\"contractName\": *\"$cname\"" ||
        pet_die "$ref has no $art naming $cname: built before ledger.sh's" \
            "contract; build the images at the current commit and set" \
            "mac.env's PET_LEDGER_TAG (D93, 3)"
    echo "ok   $ref has $art ($cname)"
done

mkdir -p "$kit/files" "$kit/images"
cp "$downloads"/* "$kit/files/"
cp -r "$PET_TAK_PKG_DIR" "$kit/tak-packages"
copy_scripts

echo "== the TAK base images, by tag, with their pinned index"
: > "$kit/images/images.txt"
grep -E '^(eclipse-temurin|postgres):' "$PET_DEPLOY/base-images.txt" | while read -r tag digest _; do
    name=${tag%%:*}
    file=$name.tar
    docker image inspect "$name@$digest" >/dev/null ||
        pet_die "$name@$digest is not in this PC's Docker"
    docker tag "$name@$digest" "$tag"
    [ "$(docker image inspect -f '{{.Id}}' "$tag")" = "$digest" ] || pet_die "$tag is not $digest"
    # Both chips' content, so the Intel Mac's build resolves too (D103, b).
    for arch in arm64 amd64; do
        docker image inspect --platform "linux/$arch" "$tag" >/dev/null 2>&1 ||
            pet_die "$tag has no linux/$arch content in this PC's Docker"
    done
    docker save -o "$kit/images/$file" "$tag"
    echo "$name $digest $file" >> "$kit/images/images.txt"
    echo "ok   $file: $(du -h "$kit/images/$file" | cut -f1), $tag, index $digest"
done
[ "$(grep -c . "$kit/images/images.txt")" = 2 ] || pet_die "expected two TAK base images"

echo "== the ledger images, arm64 and amd64, by mac.env's PET_LEDGER_TAG ($tag)"
# Each by its linux/<arch> manifest's digest, which pet-mac.sh start checks
# once loaded (D88, a): every build's attestation changes an image's ID,
# not its manifest (Corrections 3.30). pet-mac.sh takes the lines whose
# tag ends in its Mac's own architecture (D103, b).
echo "# <tag> <its linux/<arch> manifest digest> <file> (D88, a; D103, b)" > "$kit/images/ledger-images.txt"
for arch in arm64 amd64; do
    for name in chain gateway; do
        ref=pet/$name:$tag-$arch
        file=pet-$name-$tag-$arch.tar
        id=$(docker image inspect -f '{{.Id}}' "$ref") ||
            pet_die "$ref is not in this PC's Docker: build it (PET_LEDGER_TAG=$tag ledger.sh pc-arm64 build, or pc)"
        [ "$(docker image inspect -f '{{.Os}}/{{.Architecture}}' "$ref")" = "linux/$arch" ] ||
            pet_die "$ref is not linux/$arch"
        m=$(docker image inspect --platform "linux/$arch" -f '{{.Descriptor.Digest}}' "$ref")
        docker save -o "$kit/images/$file" "$ref"
        # The saved file's own index names that manifest.
        tar -xOf "$kit/images/$file" "blobs/sha256/${id#sha256:}" | grep -q "\"$m\"" ||
            pet_die "$file: its index does not name the manifest $m"
        echo "$ref $m $file" >> "$kit/images/ledger-images.txt"
        echo "ok   $file: $(du -h "$kit/images/$file" | cut -f1), $ref, $arch manifest $m, SHA-256 $(pet_sha256 "$kit/images/$file")"
    done
done

echo "== SHA256SUMS"
make_sums
echo "ok   $(grep -c . "$kit/SHA256SUMS") files, $(du -sh "$kit" | cut -f1); SHA256SUMS itself: $(pet_sha256 "$kit/SHA256SUMS")"
echo "PET: the Mac kit is in $kit (not sent: D102, 3)"
