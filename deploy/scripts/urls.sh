#!/bin/sh
# PET (B1, S5; D70, 4c; D79, 3): list every http or https address in
# witec-demo-main's own files (not node_modules, artifacts or cache), each
# with its file and line, so that nothing outside the private network is
# fetched unnoticed. package-lock.json gets one line per host instead: its
# registry.npmjs.org addresses are npm ci's, in the chain image's build,
# and the rest are funding links npm never fetches. Run before the
# gateway's first run, and after any change to witec-demo-main; read the
# list, since a listed address is not necessarily fetched (a licence
# comment, an SVG namespace, a link no one clicks). Usage: urls.sh
set -eu
cd "$(dirname "$0")/../../witec-demo-main"
re="https?://[^\"' )<>\`]+"
find . \( -name node_modules -o -name artifacts -o -name cache -o -name .git \) \
    -prune -o -type f ! -name package-lock.json -print | LC_ALL=C sort |
    while read -r f; do
        grep -nIoE "$re" "$f" | sed "s|^|${f#./}:|"
    done
grep -oE "$re" package-lock.json | sed -E 's|^https?://([^/]*).*|\1|' |
    LC_ALL=C sort | uniq -c | sed 's|^ *\([0-9]*\) \(.*\)|package-lock.json: \1 addresses at \2|'
