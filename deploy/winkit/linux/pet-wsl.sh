#!/bin/sh
# PET's Windows kit, its Linux side (D115, 2; Corrections 3.61, 3.62): run
# by pet-win.ps1, as root, inside the kit's own WSL distribution, PET
# (Ubuntu 24.04.5 from the package). It works only on its own Linux paths:
# no Windows path is ever given to it (pet-win.ps1 copies what it needs into
# /opt/pet through \\wsl.localhost\PET), so a Windows user name with spaces
# never reaches a Linux command. Nothing here uses the network: Docker
# Engine comes from the package's .deb files, the images from its image
# files, TAK Server from the user's own tak.gov files.
#   /opt/pet/kit        the kit's Linux part (deploy/, tak-packages/, debs/,
#                       images/*.txt, this script; state/ for its logs)
#   /opt/pet/incoming   what pet-win.ps1 copies in, used, then emptied
#   /opt/pet/tak-files  the user's four tak.gov files (build-tak)
#   /root/pet-secrets   the package's key set (700; inside, 755 and 644)
# Each command prints PASS, FAIL, INFO and WARN lines, and exits 0 only with
# no FAIL. It prints no password, key, position or serial number, except
# "key", which pet-win.ps1 reads and never shows or writes.
set -u
PET=/opt/pet
KIT=$PET/kit
IN=$PET/incoming
ST=$KIT/state
export PET_KIT_DIR=$KIT
export PET_SECRETS_DIR=/root/pet-secrets
export PET_TAK_DIR=$PET/tak-files
HOST=win
DEVICE_NAME=pet-device
TAK_DB=pet-tak-tak-db-1
DASHBOARD=pet-ledger-dashboard-1
CONTAINERS="pet-tak-tak-db-1 pet-tak-takserver-1 pet-ledger-chain-1 pet-ledger-gateway-1 pet-ledger-dashboard-1"
DOCKER_VERSION=29.9.0
fail=0
ok() { echo "PASS $*"; }
bad() { echo "FAIL $*"; fail=1; }
info() { echo "INFO $*"; }
warn() { echo "WARN $*"; }
done_() { exit "$fail"; }
mkdir -p "$ST" 2>/dev/null

docker_up() { docker info >/dev/null 2>&1; }

# --- setup: once, on the new distribution (pet-win.ps1 start) -------------
setup() {
    [ "$(id -u)" -eq 0 ] || { bad "not root"; done_; }
    . /etc/os-release
    if [ "$VERSION_ID" = 24.04 ]; then ok "the kit's distribution: $PRETTY_NAME"; else
        bad "the kit's distribution is $PRETTY_NAME, not Ubuntu 24.04"; done_; fi
    # systemd (Docker's service needs it) and root as the only user: no
    # personal Linux user is made (Ubuntu's first-run set-up never runs).
    cat > /etc/wsl.conf <<'EOF'
[boot]
systemd=true
[user]
default=root
EOF
    ok "/etc/wsl.conf: systemd on, root the distribution's only user"
    # Nothing in the distribution reaches the network by itself: Ubuntu's
    # update and news timers masked (as this PC's quiet-ubuntu.sh, D73).
    m=
    for u in snapd.service snapd.socket snapd.seeded.service apt-daily.timer apt-daily.service \
             apt-daily-upgrade.timer apt-daily-upgrade.service unattended-upgrades.service \
             motd-news.timer motd-news.service ua-timer.timer ua-timer.service apt-news.service \
             esm-cache.service ubuntu-advantage.service update-notifier-download.timer \
             update-notifier-download.service update-notifier-motd.timer update-notifier-motd.service \
             fwupd-refresh.timer fwupd-refresh.service; do
        if [ -e "/usr/lib/systemd/system/$u" ] || [ -e "/etc/systemd/system/$u" ]; then
            systemctl mask --now "$u" >/dev/null 2>&1 || systemctl mask "$u" >/dev/null 2>&1
            m="$m $u"
        fi
    done
    [ -f /etc/default/motd-news ] && sed -i 's/^ENABLED=.*/ENABLED=0/' /etc/default/motd-news
    ok "Ubuntu's update and news services masked:${m:- none present}"
    done_
}

# --- docker: Docker Engine from the package's .deb files, no network -------
docker_install() {
    if command -v docker >/dev/null 2>&1 && docker version --format '{{.Server.Version}}' 2>/dev/null | grep -qx "$DOCKER_VERSION"; then
        ok "Docker Engine $DOCKER_VERSION already installed and running"
        done_
    fi
    [ -d /run/systemd/system ] || { bad "systemd is not running in the kit's distribution: 'PET start' again"; done_; }
    for d in "$KIT/debs/ubuntu" "$KIT/debs/docker"; do
        [ -n "$(ls "$d"/*.deb 2>/dev/null)" ] || { bad "no .deb files in $d: 'PET start' again"; done_; }
    done
    if (cd "$KIT/debs" && sha256sum -c --quiet SHA256SUMS) >"$ST/debs-check.txt" 2>&1; then
        ok "the package's $(grep -c . "$KIT/debs/SHA256SUMS") .deb files match their SHA256SUMS"
    else
        bad "the .deb files differ from their SHA256SUMS: $(head -n 2 "$ST/debs-check.txt" | tr '\n' ' ')"; done_
    fi
    mkdir -p /etc/docker
    # Published ports on 127.0.0.1 only (D71, 6), as on this PC (D72).
    cat > /etc/docker/daemon.json <<'EOF'
{
  "ip": "127.0.0.1",
  "features": { "containerd-snapshotter": true }
}
EOF
    if DEBIAN_FRONTEND=noninteractive dpkg -i "$KIT"/debs/ubuntu/*.deb "$KIT"/debs/docker/*.deb >"$ST/dpkg.log" 2>&1; then
        ok "Docker Engine and its Ubuntu packages installed from the package's files (state/dpkg.log), nothing downloaded"
    else
        bad "dpkg could not install the package's .deb files: $(grep -m1 -i 'error\|depends' "$ST/dpkg.log")"; done_
    fi
    systemctl enable --now docker >/dev/null 2>&1
    i=0
    until docker_up; do i=$((i + 1)); [ $i -le 30 ] || break; sleep 1; done
    v=$(docker version --format '{{.Server.Version}}' 2>/dev/null)
    if [ "$v" = "$DOCKER_VERSION" ]; then ok "Docker Engine $v is running in the kit's distribution"; else
        bad "Docker Engine is not running (version: ${v:-none}): see state/dpkg.log"; fi
    c=$(docker compose version --short 2>/dev/null); b=$(docker buildx version 2>/dev/null | awk '{print $2}')
    info "docker compose $c, buildx $b"
    done_
}

# --- load: the images, each by its pinned digest or recorded manifest ------
load() {
    docker_up || { bad "Docker Engine is not running: 'PET start'"; done_; }
    while read -r name digest file; do
        case $name in "" | \#*) continue ;; esac
        if docker image inspect "$name@$digest" </dev/null >/dev/null 2>&1; then
            ok "base image $name@$(echo "$digest" | cut -c1-19)... already loaded"; continue
        fi
        if [ -f "$IN/images/$file" ] && docker load -i "$IN/images/$file" </dev/null >>"$ST/docker-load.log" 2>&1 &&
                docker image inspect "$name@$digest" </dev/null >/dev/null 2>&1; then
            ok "base image loaded from images/$file, at its pinned digest"
        else
            bad "base image $name from images/$file: see state/docker-load.log in the kit's distribution"
        fi
    done < "$KIT/images/images.txt"
    while read -r ref digest file; do
        case $ref in *-amd64) ;; *) continue ;; esac
        short=$(echo "$digest" | cut -c1-19)
        got=$(docker image inspect --platform linux/amd64 -f '{{.Descriptor.Digest}}' "$ref" </dev/null 2>/dev/null)
        if [ "$got" = "$digest" ]; then ok "ledger image $ref already loaded, its manifest $short... as recorded"; continue; fi
        [ -f "$IN/images/$file" ] && docker load -i "$IN/images/$file" </dev/null >>"$ST/docker-load.log" 2>&1
        got=$(docker image inspect --platform linux/amd64 -f '{{.Descriptor.Digest}}' "$ref" </dev/null 2>/dev/null)
        if [ "$got" = "$digest" ]; then ok "ledger image $ref loaded from images/$file, its manifest $short... as recorded"; else
            bad "ledger image $ref from images/$file: manifest ${got:-none}, recorded $digest"; fi
    done < "$KIT/images/ledger-images.txt"
    done_
}

# What load still needs: the image files not loaded yet, one per line.
need_images() {
    if ! docker_up; then
        awk '!/^#/ && NF {print $3}' "$KIT/images/images.txt"
        awk '!/^#/ && $1 ~ /-amd64$/ {print $3}' "$KIT/images/ledger-images.txt"
        exit 0
    fi
    while read -r name digest file; do
        case $name in "" | \#*) continue ;; esac
        docker image inspect "$name@$digest" </dev/null >/dev/null 2>&1 || echo "$file"
    done < "$KIT/images/images.txt"
    while read -r ref digest file; do
        case $ref in *-amd64) ;; *) continue ;; esac
        [ "$(docker image inspect --platform linux/amd64 -f '{{.Descriptor.Digest}}' "$ref" </dev/null 2>/dev/null)" = "$digest" ] || echo "$file"
    done < "$KIT/images/ledger-images.txt"
}

# --- build-tak: TAK's two images, from the user's tak.gov files ------------
build_tak() {
    docker_up || { bad "Docker Engine is not running: 'PET start' first"; done_; }
    if sh "$KIT/deploy/scripts/up.sh" "$HOST" --build-only >"$ST/build-tak.log" 2>&1; then
        ok "TAK's two images built with no network (state/build-tak.log in the kit's distribution)"
        docker image ls --format '{{.Repository}}:{{.Tag}}' | grep '^pet/tak' | while read -r l; do info "image $l"; done
    else
        bad "the TAK build: $(grep -m1 'PET:' "$ST/build-tak.log" || tail -n 1 "$ST/build-tak.log")"
    fi
    done_
}

# --- secrets: the key set, from /opt/pet/incoming into /root/pet-secrets ---
same_secrets() {
    [ -f "$PET_SECRETS_DIR/SHA256SUMS" ] && cmp -s "$1/SHA256SUMS" "$PET_SECRETS_DIR/SHA256SUMS" || return 1
    (cd "$PET_SECRETS_DIR" && sha256sum -c --quiet SHA256SUMS) >/dev/null 2>&1 || return 1
    n=$(cd "$PET_SECRETS_DIR" && find . -type f ! -name SHA256SUMS | grep -c .)
    [ "$n" -eq "$(grep -c . "$1/SHA256SUMS")" ]
}

secrets_as_listed() {
    if [ ! -f "$PET_SECRETS_DIR/SHA256SUMS" ]; then
        bad "no key set in the kit's distribution: 'PET secrets' copies it in (the guide, section 4)"; return 1
    fi
    if ! (cd "$PET_SECRETS_DIR" && sha256sum -c SHA256SUMS) >"$ST/secrets-check.txt" 2>&1; then
        bad "the key set in the kit's distribution differs from its manifest: 'PET secrets' again"; return 1
    fi
    sed 's/^[0-9a-f]*  //' "$PET_SECRETS_DIR/SHA256SUMS" > "$ST/secrets-listed.txt"
    l=$(cd "$PET_SECRETS_DIR" && find . -type f ! -name SHA256SUMS | sed 's#^\./##' | grep -vxF -f "$ST/secrets-listed.txt" | head -n 3 | tr '\n' ' ')
    if [ -n "$l" ]; then bad "the key set in the kit's distribution holds files its manifest does not list: 'PET secrets' again"; return 1; fi
    ok "the key set in the kit's distribution matches its manifest, $(grep -c . "$ST/secrets-listed.txt") files, and holds nothing else (D89)"
}

secrets_install() {
    src=$IN/pet-secrets
    if [ ! -f "$src/SHA256SUMS" ]; then bad "nothing to copy: the key set did not reach the kit's distribution"; done_; fi
    if (cd "$src" && sha256sum -c --quiet SHA256SUMS) >"$ST/secrets-source.txt" 2>&1; then
        ok "the key set's pet-secrets reached the kit's distribution as its SHA256SUMS lists ($(grep -c . "$src/SHA256SUMS") files)"
    else
        rm -rf "$src"; bad "the key set's copy differs from its SHA256SUMS: run 'PET secrets' again"; done_
    fi
    if same_secrets "$src"; then
        ok "the kit's distribution already holds exactly this key set: nothing replaced"
    else
        if docker_up && [ -n "$(docker ps -q 2>/dev/null)" ]; then
            rm -rf "$src"; bad "the servers are running with the old key set: 'PET down' first, then this again"; done_
        fi
        new=$PET_SECRETS_DIR.new
        rm -rf "$new"; mkdir -p "$new"; chmod 700 "$new"
        sed 's/^[0-9a-f]*  //' "$src/SHA256SUMS" | while read -r f; do
            mkdir -p "$new/$(dirname "$f")"; cp "$src/$f" "$new/$f"
        done
        cp "$src/SHA256SUMS" "$new/SHA256SUMS"
        if ! (cd "$new" && sha256sum -c --quiet SHA256SUMS) >/dev/null 2>&1; then
            rm -rf "$new" "$src"; bad "the copy did not match its manifest: nothing replaced; run this again"; done_
        fi
        rm -rf "$PET_SECRETS_DIR"; mv "$new" "$PET_SECRETS_DIR"
        # 700 for the folder; inside, 755 and 644, so TAK's own user in its
        # container (uid 1491) can read its certificates (Corrections 3.58).
        find "$PET_SECRETS_DIR" -type d -exec chmod 755 {} +
        find "$PET_SECRETS_DIR" -type f -exec chmod 644 {} +
        chmod 700 "$PET_SECRETS_DIR"
        ok "the key set copied into the kit's distribution (/root/pet-secrets): only the files its manifest lists"
    fi
    rm -rf "$src"
    secrets_as_listed || done_
    if [ -e "$PET_SECRETS_DIR/ca/ca.key" ] || grep -q '^PET_CA_KEY_PASSPHRASE=' "$PET_SECRETS_DIR/secrets.env"; then
        bad "the demo CA's key or its passphrase is in the key set: it must not be; do not use the package: stop here, and report it with the kit's report"; done_
    fi
    if grep -q "^PET_GATEWAY_PHONE_KEYS=$DEVICE_NAME:[A-Za-z0-9]\{16,\}" "$PET_SECRETS_DIR/secrets.env"; then
        ok "the gateway key for $DEVICE_NAME is in the key set (never shown)"
    else
        bad "no gateway key for $DEVICE_NAME in the key set: unzip the package again"
    fi
    [ -f "$PET_SECRETS_DIR/hosts/$HOST.env" ] || bad "no hosts/$HOST.env in the key set: this is not the Windows package's key set"
    done_
}

key() { # the device's gateway key, for pet-win.ps1 only (never shown by it)
    sed -n 's/^PET_GATEWAY_PHONE_KEYS=//p' "$PET_SECRETS_DIR/secrets.env" 2>/dev/null |
        tr ',' '\n' | sed -n "s/^$DEVICE_NAME://p" | head -n 1
}

# --- up, down, status ------------------------------------------------------
up() {
    docker_up || { bad "Docker Engine is not running: 'PET start' first"; done_; }
    secrets_as_listed || done_
    if [ -e "$PET_SECRETS_DIR/ca/ca.key" ] || grep -q '^PET_CA_KEY_PASSPHRASE=' "$PET_SECRETS_DIR/secrets.env"; then
        bad "the demo CA's key or its passphrase is in the key set: do not use the package: stop here, and report it with the kit's report"; done_
    fi
    [ -f "$PET_SECRETS_DIR/hosts/$HOST.env" ] || { bad "no hosts/$HOST.env in the key set: 'PET secrets' again"; done_; }
    a=$(sh "$KIT/deploy/scripts/host-addr.sh" "$HOST" 2>&1) || { bad "the key set's address: $(echo "$a" | tail -n 1 | sed 's/^PET: //')"; done_; }
    # host-addr.sh: the bind address, the publish address, the server
    # certificate's name (as pet-mac.sh reads it)
    set -- $a
    if [ "${1:-}" = 127.0.0.1 ] && [ "${2:-}" = 127.0.0.1 ]; then
        ok "127.0.0.1: the device on its USB cable or BlueStacks, through adb reverse; nothing listens on any network (D103, a)"
    else
        bad "the key set names ${1:-nothing}, published on ${2:-nothing}, not 127.0.0.1: this is not the Windows package's key set"; done_
    fi
    for img in pet/takserver pet/tak-db; do
        docker image ls --format '{{.Repository}}' | grep -qx "$img" || { bad "TAK's image $img is not built: 'PET build-tak' first"; done_; }
    done
    if sh "$KIT/deploy/scripts/up.sh" "$HOST" >"$ST/up-tak.log" 2>&1; then ok "TAK Server is up (state/up-tak.log)"; else
        bad "TAK: $(grep -m1 'PET:' "$ST/up-tak.log" || tail -n 1 "$ST/up-tak.log")"; done_; fi
    if sh "$KIT/deploy/scripts/ledger.sh" "$HOST" up >"$ST/up-ledger.log" 2>&1; then ok "the chain and the gateway are up (state/up-ledger.log)"; else
        bad "the ledger group: $(grep -m1 'PET:' "$ST/up-ledger.log" || tail -n 1 "$ST/up-ledger.log")"; done_; fi
    if sh "$KIT/deploy/scripts/check.sh" "$HOST" >"$ST/up-check-tak.log" 2>&1; then
        ok "TAK's check: $(tail -n 1 "$ST/up-check-tak.log" | sed 's/^PET check: //') (state/up-check-tak.log)"
    else
        bad "TAK's check: $(tail -n 1 "$ST/up-check-tak.log" | sed 's/^PET check: //'): $(grep -m1 '^FAIL' "$ST/up-check-tak.log")"
    fi
    if sh "$KIT/deploy/scripts/ledger.sh" "$HOST" check >"$ST/up-check-ledger.log" 2>&1; then
        ok "the ledger check: $(tail -n 1 "$ST/up-check-ledger.log" | sed 's/^PET ledger check: //') (state/up-check-ledger.log)"
    else
        bad "the ledger check: $(tail -n 1 "$ST/up-check-ledger.log" | sed 's/^PET ledger check: //'): $(grep -m1 '^FAIL' "$ST/up-check-ledger.log")"
    fi
    done_
}

down() {
    docker_up || { info "Docker Engine is not running: nothing to stop"; done_; }
    if PET_FOR_BUILD=1 sh "$KIT/deploy/scripts/ledger.sh" "$HOST" down >"$ST/down.log" 2>&1 &&
            PET_FOR_BUILD=1 sh "$KIT/deploy/scripts/down.sh" "$HOST" >>"$ST/down.log" 2>&1; then
        ok "TAK Server, the chain and the gateway stopped"
    else
        bad "down: see state/down.log in the kit's distribution"
    fi
    n=$(docker ps -aq 2>/dev/null | grep -c .)
    if [ "$n" -eq 0 ]; then ok "no container left"; else bad "$n containers left"; fi
    done_
}

status() {
    if docker_up; then
        ok "Docker Engine is running in the kit's distribution"
        docker ps --format '{{.Names}} {{.Status}}' 2>&1 | while read -r l; do info "container $l"; done
    else
        info "Docker Engine is not running"
    fi
    done_
}

stack() { # exit 0 when all five containers run
    n=$(docker ps --format '{{.Names}}' 2>/dev/null)
    for c in $CONTAINERS; do echo "$n" | grep -qx "$c" || exit 1; done
    exit 0
}

clear_reports() {
    stack_ok=0; (stack) && stack_ok=1
    [ "$stack_ok" -eq 1 ] || { bad "the servers are not running: 'PET up' first"; done_; }
    if sh "$KIT/deploy/scripts/reset.sh" "$HOST" --yes >"$ST/clear-reports.log" 2>&1; then
        ok "TAK Server's stored data deleted (reports, packages), its certificates kept, TAK started again"
    else
        bad "reset: $(grep -m1 'PET:' "$ST/clear-reports.log" || tail -n 1 "$ST/clear-reports.log"); see state/clear-reports.log"
    fi
    done_
}

# --- TAK Server's reports, read only: counts, never a position ------------
tak_sql() { docker exec -i -u postgres "$TAK_DB" psql -d cot -At -F ' ' -v ON_ERROR_STOP=1 2>/dev/null; }
mark() {
    r=$(echo 'select coalesce(max(id), 0) from cot_router;' | tak_sql) || exit 1
    case $r in "" | *[!0-9]*) exit 1 ;; esac
    echo "$r"
}
reports() { # mark: "<new> <no-fix at (0, 0) or with no point> <not a manual point>"
    case ${1:-} in "" | *[!0-9]*) exit 1 ;; esac
    echo "select count(*), count(*) filter (where event_pt is null or ST_Distance(event_pt::geography, ST_SetSRID(ST_MakePoint(0, 0), 4326)::geography) < 1000), count(*) filter (where how is distinct from 'h-e') from cot_router where id > $1 and uid like 'ANDROID-%';" | tak_sql
}
positions() { # TAK's reports from a device that hold a real position
    echo "select count(*) from cot_router where uid like 'ANDROID-%' and event_pt is not null and ST_Distance(event_pt::geography, ST_SetSRID(ST_MakePoint(0, 0), 4326)::geography) >= 1000;" | tak_sql
}

# The dashboard's record list, as text (no positions), as pet-mac.sh's.
records() {
    docker exec -i "$DASHBOARD" python - <<'EOF'
import json, sys, time, urllib.request
B = "http://127.0.0.1:5480"
def get(p):
    with urllib.request.urlopen(B + p, timeout=20) as r:
        return json.load(r)
h = get("/health")
if not h.get("connected"):
    sys.exit("the dashboard answers, but its chain does not")
n = int(h.get("total_records") or 0)
t = lambda s: time.strftime("%Y-%m-%d %H:%M:%S UTC", time.gmtime(int(s)))
print("PET demonstration: the dashboard's record list, saved by PET end")
print("Saved: " + t(time.time()))
print("No positions: a record on the chain holds only its package's SHA-256.")
print("")
print("Chain: %s, chain ID %s (a local chain: its records are gone once the servers stop)"
      % (h.get("chain_name"), h.get("chain_id")))
print("PET_Contract: %s" % h.get("contract_address"))
if h.get("chain_run"):
    print("This run of the chain (its deploy block's hash): %s" % h.get("chain_run"))
print("Latest block: %s" % h.get("latest_block"))
print("Records: %d" % n)
bad = 0
for i in range(1, n + 1):
    print("")
    print("Record %d" % i)
    try:
        r = get("/get-chain-of-custody?recordId=%d" % i)
        d = r["record_details"]
        assert r.get("success")
    except Exception:
        print("  COULD NOT BE READ")
        bad += 1
        continue
    fp = str(d.get("fileHash", ""))
    print("  SHA-256 fingerprint: " + (fp[2:] if fp.startswith("0x") else fp))
    print("  Created: " + t(d.get("createdAt") or 0))
    print("  Status: " + ("Active" if d.get("isActive") else "Inactive"))
    print("  Verifications: %s" % r.get("total_verifications"))
    print("  Transaction: %s" % (d.get("creation_transaction") or "not found"))
sys.exit(1 if bad else 0)
EOF
}

containers() { docker ps -aq 2>/dev/null | grep -c .; }

case ${1:-} in
    setup) setup ;;
    docker) docker_install ;;
    load) load ;;
    need-images) need_images ;;
    build-tak) build_tak ;;
    secrets) secrets_install ;;
    secrets-check) secrets_as_listed; done_ ;;
    key) key ;;
    up) up ;;
    down) down ;;
    status) status ;;
    stack) stack ;;
    clear-reports) clear_reports ;;
    mark) mark ;;
    reports) reports "${2:-}" ;;
    positions) positions ;;
    records) records ;;
    containers) containers ;;
    *) echo "usage: pet-wsl.sh setup|docker|load|need-images|build-tak|secrets|secrets-check|key|up|down|status|stack|clear-reports|mark|reports <mark>|positions|records|containers" >&2; exit 2 ;;
esac
