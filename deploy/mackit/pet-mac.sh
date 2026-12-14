#!/bin/sh
# PET's Mac kit (D74, 2; D81; D84; D86; D103; D111): the one script the
# Mac's user runs, in Terminal, from the kit's folder (~/PET-mac-kit). It
# needs no administrator rights, changes nothing outside the kit's folder
# but ~/pet-secrets and what Colima and Docker are told to keep inside the
# kit, and writes each step's PASS/FAIL/INFO/WARN lines to a report in
# state/ that is safe to send if something goes wrong (no passwords, keys,
# positions or serial numbers; the home folder is shown as ~). The kit
# carries the files for both chips and picks by uname -m (D103, b): arm64
# (Apple silicon) or x86_64 (Intel). Every step is safe to run again, and
# running it again is the way to recover.
# THE MAC:
#   sh pet-mac.sh check      verifies every kit file by SHA-256, clears
#                            macOS's download quarantine from the kit's own
#                            files, checks the Mac (macOS, chip, memory,
#                            processors, free space, firewall, Docker
#                            Desktop, ports), picks Lima by the macOS
#                            version and unpacks the tools for this chip
#                            into state/; sizes Colima's VM
#   sh pet-mac.sh start      starts Colima's VM (vz, the kit's own VM image,
#                            nothing downloaded), with Lima 2.2.1 instead if
#                            2.1.2 will not start on macOS 26; loads the two
#                            TAK base images and the two ledger images from
#                            the kit's image files, each confirmed by its
#                            pinned digest or recorded manifest (D88, a)
#   sh pet-mac.sh build-tak  builds the two TAK images with no network, from
#                            the package's four tak.gov files (D119: in its
#                            tak-server folder, or PET_TAK_DIR), each first
#                            checked against the guide's SHA-256, and the
#                            kit's package folder
#   sh pet-mac.sh secrets    D111: copies the package's key set (key set 1)
#                            into ~/pet-secrets, only the files its manifest
#                            lists, and checks it
# THE PHONE (an Android phone on its USB cable; adb is Google's
# Platform-Tools, which the user downloads: ~/Downloads/platform-tools, or
# PET_ADB):
#   sh pet-mac.sh device     what is on the phone (reads only)
#   sh pet-mac.sh atak       ATAK on a phone with none, from the package's
#                            atak/atak.apk (D119: tak.gov's SDK build),
#                            refused unless its SHA-256 is the SDK build's
#   sh pet-mac.sh plugin <SHA-256>   the plugin installed or updated,
#                            refused unless its SHA-256 is the one the user
#                            was sent separately (D47); then how to load it
#   sh pet-mac.sh maps       the USGS map sources into ATAK's folder
#   sh pet-mac.sh package    the key set's connection package pushed, ATAK
#                            imports it, then every copy left on the phone
#                            deleted (D97)
#   sh pet-mac.sh key [show] the phone's gateway key typed into the plugin
#                            by adb; "show" shows it on the screen only, for
#                            typing by hand, and writes it nowhere
# THE DEMONSTRATION:
#   sh pet-mac.sh up         refuses unless ~/pet-secrets matches its
#                            manifest, with hosts/mac.env naming 127.0.0.1
#                            (the phone on its cable, D103, a); then the
#                            kit's Lima rule forwards TAK's two ports and the
#                            gateway's to that address only, and TAK and the
#                            ledger group start
#   sh pet-mac.sh phone      the phone linked in the order that works
#                            (Corrections 3.52): ATAK force-stopped, 8443
#                            and 5443 linked, ATAK opened, its position from
#                            the phone's own Location and Wi-Fi, then 8089;
#                            a no-fix (0, 0) report stops it
#   sh pet-mac.sh end        the run's record list saved (no positions),
#                            then everything stopped; says when it is safe
#                            to close
#   sh pet-mac.sh clear-reports   TAK Server's stored reports (the phone's
#                            positions) deleted, its certificates kept
#   sh pet-mac.sh down | status | stop
# Colima, Lima and Docker keep their state in state/ (COLIMA_HOME,
# LIMA_HOME, COLIMA_CACHE_HOME, DOCKER_CONFIG), so no Colima profile, Lima
# override or Docker context already on the Mac is used or changed (D84,
# 3). PATH is the kit's tools and the system's only: no other colima,
# limactl or docker is run.
set -u

KIT=$(cd "$(dirname "$0")" && pwd)
ST=$KIT/state
FILES=$KIT/files
LIMA_PRIMARY=2.1.2
LIMA_ALTERNATE=2.2.1
LIMA_MACOS15=1.2.3
# What the kit gives Colima at most (deploy/hosts/mac.env).
CAP_CPUS=6
CAP_MEM_GIB=10
CAP_DISK_GIB=60
PORTS="8089 8443 5443"
FW=${PET_FIREWALL_TOOL:-/usr/libexec/ApplicationFirewall/socketfilterfw}

export PET_KIT_DIR=$KIT
export COLIMA_HOME=$ST/colima
export LIMA_HOME=$ST/lima
export COLIMA_CACHE_HOME=$ST/cache
export DOCKER_CONFIG=$ST/docker
export DOCKER_HOST=unix://$COLIMA_HOME/default/docker.sock
unset XDG_CONFIG_HOME XDG_CACHE_HOME
# The secrets, by USB at the meeting (D72, 2; D87, 2; D88, b): never in
# the kit, which is mounted in the VM alone until up adds this folder.
export PET_SECRETS_DIR=$HOME/pet-secrets
# The kit's Lima rule (D87, 1): Lima reads it at each start of the VM.
RULE=$LIMA_HOME/_config/override.yaml
# How long up waits for Lima to forward each port (tests: shorter).
FWD_WAIT=${PET_FWD_WAIT:-120}
# PET_KIT_TEST_PATH: only the PC's tests set it, for stand-in macOS tools.
SYSPATH=${PET_KIT_TEST_PATH:+$PET_KIT_TEST_PATH:}/usr/bin:/bin:/usr/sbin:/sbin
# D103, b: this Mac's chip picks the kit's files, the VM's architecture
# and the ledger images; deploy/hosts/mac.env reads PET_MAC_PLATFORM.
CHIP=$(PATH=$SYSPATH uname -m 2>/dev/null)
case $CHIP in
    arm64)
        COLIMA_FILE=colima-Darwin-arm64
        LIMA_ARCH=Darwin-arm64
        DOCKER_TGZ=docker-29.9.0.tgz
        COMPOSE_FILE=docker-compose-darwin-aarch64
        BUILDX_FILE=buildx-v0.38.0.darwin-arm64
        VM_IMAGE=ubuntu-24.04-minimal-cloudimg-arm64-docker.raw.gz
        VM_ARCH=aarch64
        IMG_ARCH=arm64 ;;
    x86_64)
        COLIMA_FILE=colima-Darwin-x86_64
        LIMA_ARCH=Darwin-x86_64
        DOCKER_TGZ=docker-29.9.0-x86_64.tgz
        COMPOSE_FILE=docker-compose-darwin-x86_64
        BUILDX_FILE=buildx-v0.38.0.darwin-amd64
        VM_IMAGE=ubuntu-24.04-minimal-cloudimg-amd64-docker.raw.gz
        VM_ARCH=x86_64
        IMG_ARCH=amd64 ;;
    *) IMG_ARCH= ;;
esac
export PET_MAC_PLATFORM=linux/${IMG_ARCH:-unknown}
# adb, from Google's Platform-Tools, which the user downloads (Google's
# terms do not let PET pass it on; D103, a): the version the guide pins.
ADB=${PET_ADB:-$HOME/Downloads/platform-tools/adb}
ADB_PINNED=37.0.1
# D111: the package, unzipped in ~/Downloads, and its key set.
PKG_DIR=${PET_PACKAGE_DIR:-$HOME/Downloads/Mac+Android_Bluestack}
# D119: tak.gov's files travel in the package, for the PET team only: TAK
# Server's four in tak-server/ (up.sh reads PET_TAK_DIR, through mac.env).
export PET_TAK_DIR=${PET_TAK_DIR:-$PKG_DIR/tak-server}
KEY_SET=${PET_KEY_SET:-key-set-1}
DEVICE_NAME=pet-device
# tak.gov's SDK builds of ATAK, by atak.apk's SHA-256 (Corrections 3.9,
# 3.55); the guide names 5.8.0.6, the build tak.gov offers.
# PET_TEST_ATAK_SHA256: only the PC's tests set it (no stand-in file has the real SHA-256).
ATAK_5806_SHA256=${PET_TEST_ATAK_SHA256:-d1117ebc8dab068fbf6c1ec497877f6586e97bac7d9b3b336f3c7773055d1149}
ATAK_5805_SHA256=48dbd9d80ea25119597b7590e617ff748ebec99e7e7d8e6b672cf9ed6a753221
ATAK_APK=${PET_ATAK_APK:-$PKG_DIR/atak/atak.apk}
ATAK_PKG=com.atakmap.app.civ
ATAK_LAUNCH=com.atakmap.app.civ/com.atakmap.app.ATAKActivityCiv
PLUGIN_PKG=com.atakmap.android.lingualinkledger.plugin
PLUGIN_BUILD=bebad572
MAP_SOURCES="USGS-Imagery.xml USGS-Topo.xml"
# The groups' containers (compose projects pet-tak and pet-ledger).
TAK_DB=pet-tak-tak-db-1
DASHBOARD=pet-ledger-dashboard-1
# How long phone waits for ATAK's first report; the tests' stand-in for sleep.
PHONE_WAIT=${PET_PHONE_WAIT:-120}
SLEEP=${PET_TEST_SLEEP:-sleep}

pass=0
fail=0
report=
say() { echo "$*" | sed "s#$HOME#~#g" | tee -a "$report"; }
ok() { say "PASS $*"; pass=$((pass + 1)); }
bad() { say "FAIL $*"; fail=$((fail + 1)); }
info() { say "INFO $*"; }
warn() { say "WARN $*"; }

begin() { # command name
    mkdir -p "$ST" "$COLIMA_HOME" "$LIMA_HOME/_config" "$COLIMA_CACHE_HOME" "$DOCKER_CONFIG/cli-plugins" "$ST/bin"
    report=$ST/report-$1-$(date -u +%Y%m%dT%H%M%SZ).txt
    : > "$report"
    say "PET Mac kit: $1, $(date -u '+%Y-%m-%d %H:%M:%S UTC'), kit at $KIT"
}

finish() {
    say "PET Mac kit: $pass passed, $fail failed. Report: $report"
    [ "$fail" -eq 0 ]
    exit $?
}

lima_dir() { echo "$ST/lima-$1"; }
use_path() {
    v=$(cat "$ST/lima-version" 2>/dev/null || echo none)
    PATH=$ST/bin:$(lima_dir "$v")/bin:$SYSPATH
    export PATH
}

sha_check() { # folder: every file in its SHA256SUMS
    (cd "$1" && if command -v shasum >/dev/null 2>&1; then shasum -a 256 -c SHA256SUMS; \
        else sha256sum -c SHA256SUMS; fi) > "$ST/sha-check.txt" 2>&1
}

gib() { echo $(($1 / 1073741824)); }

# --- check -----------------------------------------------------------------

check() {
    PATH=$SYSPATH
    export PATH
    begin check

    # The kit's folder: no spaces (scripts and Docker paths), and short
    # enough for Lima's sockets (macOS allows 104 characters).
    case $KIT in
        *[!A-Za-z0-9._/-]*) bad "the kit's folder has spaces or other characters: move it, e.g. to ~/PET-mac-kit"
            finish ;;
        *) ok "the kit's folder: $KIT" ;;
    esac
    n=$(printf '%s' "$LIMA_HOME/colima/ssh.sock.0123456789abcdef" | wc -c | tr -d ' ')
    if [ "$n" -le 100 ]; then ok "Lima's socket paths fit ($n of 104 characters)"; else
        bad "the kit's folder is too deep for Lima's sockets ($n of 104 characters): move it nearer ~"; fi

    # Every file, before anything runs.
    if sha_check "$KIT"; then
        ok "every kit file matches SHA256SUMS ($(grep -c . "$KIT/SHA256SUMS") files)"
    else
        bad "kit files differ from SHA256SUMS: $(grep -v ': OK$' "$ST/sha-check.txt" | head -n 3 | tr '\n' ' ')"
        finish
    fi
    # macOS's warning when a downloaded program first runs (D73, 1): the
    # kit's own files, now checked, lose the download quarantine.
    q=0
    for f in $(find "$KIT" -path "$ST" -prune -o -type f -print); do
        if xattr -p com.apple.quarantine "$f" >/dev/null 2>&1; then
            xattr -d com.apple.quarantine "$f" 2>/dev/null && q=$((q + 1))
        fi
    done
    ok "macOS's download quarantine cleared from $q of the kit's own files, after the SHA-256 check"

    # The Mac.
    v=$(sw_vers -productVersion 2>/dev/null)
    major=${v%%.*}
    case $major in "" | *[!0-9]*) major=0 ;; esac
    info "macOS $v (build $(sw_vers -buildVersion 2>/dev/null)), $(sysctl -n hw.model 2>/dev/null)"
    case $CHIP in
        arm64) ok "Apple silicon (arm64): the kit's arm64 files" ;;
        x86_64) ok "an Intel chip (x86_64): the kit's Intel files (D103, b)" ;;
        *) bad "this Mac's chip is ${CHIP:-not known}: the kit is for Apple silicon (arm64) or Intel (x86_64)"
           finish ;;
    esac
    lima=
    if [ "$major" -ge 26 ]; then
        lima=$LIMA_PRIMARY
        ok "macOS $v: Lima $LIMA_PRIMARY, with $LIMA_ALTERNATE if Colima will not start (D84, 2)"
    elif [ "$major" -ge 15 ]; then
        lima=$LIMA_MACOS15
        ok "macOS $v: Lima $LIMA_MACOS15, built for macOS 15 (D84, 2)"
    else
        bad "macOS $v: Colima needs macOS 15.0 or later"
    fi

    mem=$(gib "$(sysctl -n hw.memsize 2>/dev/null || echo 0)")
    cpus=$(sysctl -n hw.ncpu 2>/dev/null || echo 0)
    free=$(( $(df -k "$KIT" | awk 'NR==2 {print $4}') / 1048576 ))
    info "memory ${mem} GiB, ${cpus} processors, ${free} GiB free where the kit is"
    # The VM gets what the Mac can spare with BlueStacks Air running too:
    # memory less 8 GiB, two processors left over, free space less 15 GiB.
    vm_mem=$((mem - 8)); [ $vm_mem -gt $CAP_MEM_GIB ] && vm_mem=$CAP_MEM_GIB
    vm_cpus=$((cpus - 2)); [ $vm_cpus -gt $CAP_CPUS ] && vm_cpus=$CAP_CPUS
    vm_disk=$((free - 15)); [ $vm_disk -gt $CAP_DISK_GIB ] && vm_disk=$CAP_DISK_GIB
    if [ $vm_mem -ge 6 ]; then ok "Colima's VM: $vm_mem GiB of memory"; else
        bad "too little memory: TAK Server and BlueStacks Air need at least 14 GiB together (this Mac: $mem)"; fi
    if [ $vm_cpus -ge 2 ]; then ok "Colima's VM: $vm_cpus processors"; else bad "too few processors ($cpus)"; fi
    if [ $vm_disk -ge 30 ]; then ok "Colima's VM: a $vm_disk GiB disk"; else
        bad "too little free space: at least 45 GiB is needed where the kit is ($free free)"; fi
    printf 'VM_CPUS=%s\nVM_MEM_GIB=%s\nVM_DISK_GIB=%s\n' "$vm_cpus" "$vm_mem" "$vm_disk" > "$ST/sizes.env"

    case " $(id -Gn) " in
        *" admin "*) info "this user is an administrator (the kit needs no administrator rights)" ;;
        *) info "this user is not an administrator (the kit needs none)" ;;
    esac
    if [ -x "$FW" ]; then
        info "firewall: $("$FW" --getglobalstate 2>&1 | head -n 1)"
        case $("$FW" --getblockall 2>&1) in
            *[Ee]nabled*) warn "the firewall blocks all incoming connections: a phone on the network could not reach TAK Server here (one on a USB cable can)" ;;
        esac
    else
        info "firewall: its tool is not where macOS keeps it"
    fi
    if pgrep -x com.docker.backend >/dev/null 2>&1 || pgrep -x "Docker Desktop" >/dev/null 2>&1; then
        warn "Docker Desktop is running: quit it before 'start' (it holds memory, and may hold the ports)"
    else
        ok "Docker Desktop is not running"
    fi
    for t in colima limactl docker; do
        p=$(PATH=$SYSPATH:/opt/homebrew/bin:/usr/local/bin command -v $t 2>/dev/null || true)
        [ -n "$p" ] && info "another $t is on this Mac ($p): the kit does not use it"
    done
    [ -d "$HOME/.colima" ] && info "a Colima profile is in ~/.colima: the kit does not use it"
    if [ -s "$COLIMA_HOME/default/colima.yaml" ] && colima_running; then
        info "the kit's own VM is running: the ports are not checked"
    else
        busy=
        for p in $PORTS; do
            lsof -nP -iTCP:"$p" -sTCP:LISTEN >/dev/null 2>&1 && busy="$busy $p"
        done
        if [ -z "$busy" ]; then ok "ports $PORTS are free"; else bad "in use on this Mac:$busy (TAK Server and the gateway need them)"; fi
    fi
    b=$(ls -d /Applications/BlueStacks*.app 2>/dev/null | head -n 1)
    if [ -n "$b" ]; then info "BlueStacks: $(basename "$b") (for the ATAK check, D73, 7)"; else
        info "no BlueStacks app in /Applications (the ATAK check needs BlueStacks Air)"; fi

    # The tools, unpacked into state/ (nothing outside the kit).
    if [ -n "$lima" ]; then
        unpack_tools "$lima"
        use_path
        # Each by its path in the kit, its own exit status counted: never
        # another copy found on PATH.
        r=$("$(lima_dir "$lima")/bin/limactl" --version 2>&1); rc=$?
        if [ $rc -eq 0 ]; then ok "limactl: $r"; else bad "limactl $lima will not run here: $(echo "$r" | head -n 1)"; fi
        for c in "colima version" "docker --version" "docker compose version" "docker buildx version"; do
            tool=${c%% *}
            r=$("$ST/bin/$tool" ${c#* } 2>&1); rc=$?
            r=$(echo "$r" | head -n 1)
            if [ $rc -eq 0 ] && [ -n "$r" ]; then ok "$c: $r"; else bad "$c: ${r:-no answer}"; fi
        done
    fi
    finish
}

unpack_tools() { # lima version
    cp "$FILES/$COLIMA_FILE" "$ST/bin/colima"
    chmod 755 "$ST/bin/colima"
    tar -xzf "$FILES/$DOCKER_TGZ" -C "$ST" docker/docker
    mv -f "$ST/docker/docker" "$ST/bin/docker"
    rmdir "$ST/docker" 2>/dev/null || true
    cp "$FILES/$COMPOSE_FILE" "$DOCKER_CONFIG/cli-plugins/docker-compose"
    cp "$FILES/$BUILDX_FILE" "$DOCKER_CONFIG/cli-plugins/docker-buildx"
    chmod 755 "$DOCKER_CONFIG/cli-plugins/docker-compose" "$DOCKER_CONFIG/cli-plugins/docker-buildx"
    d=$(lima_dir "$1")
    if [ ! -x "$d/bin/limactl" ]; then
        mkdir -p "$d"
        tar -xzf "$FILES/lima-$1-$LIMA_ARCH.tar.gz" -C "$d"
    fi
    echo "$1" > "$ST/lima-version"
    info "unpacked into state/ for $CHIP: colima, docker, docker-compose, docker-buildx, Lima $1"
}

colima_running() {
    use_path
    colima status </dev/null >/dev/null 2>&1
}

# --- start -----------------------------------------------------------------

start() {
    begin start
    [ -s "$ST/sizes.env" ] && [ -s "$ST/lima-version" ] || { bad "run 'sh pet-mac.sh check' first"; finish; }
    . "$ST/sizes.env"
    use_path
    if colima_running; then
        info "the kit's VM is already running"
    else
        # From the first start, nothing the VM opens on 0.0.0.0 reaches the
        # Mac's network; the address comes only with up (D87, 1).
        write_rule
        try_start || {
            v=$(cat "$ST/lima-version")
            if [ "$v" = "$LIMA_PRIMARY" ]; then
                warn "Colima did not start with Lima $LIMA_PRIMARY: trying $LIMA_ALTERNATE (D84, 2)"
                colima delete --force >>"$ST/colima.log" 2>&1
                unpack_tools "$LIMA_ALTERNATE"
                use_path
                try_start || { bad "Colima did not start with Lima $LIMA_ALTERNATE either: see state/colima.log"; finish; }
            else
                bad "Colima did not start with Lima $v: see state/colima.log"
                finish
            fi
        }
    fi
    ok "Colima's VM is running (Lima $(cat "$ST/lima-version"))"
    r=$(docker version --format 'client {{.Client.Version}}, Docker Engine {{.Server.Version}}' 2>&1)
    case $r in client*) ok "docker: $r" ;; *) bad "docker: $r" ;; esac
    s=$(docker info --format '{{.DriverStatus}}' 2>&1)
    case $s in
        *containerd*) ok "Docker keeps images in containerd, so the pinned digests resolve offline" ;;
        *) warn "Docker's image store: $s (the pinned base images may not resolve offline)" ;;
    esac
    load_images
    load_ledger_images
    finish
}

# The kit's Lima rule (D87, 1), in its own LIMA_HOME's override file. Lima
# puts the override's rules before Colima's own, and the first rule that
# matches a port the VM opens wins (Lima 1.2.3, 2.1.2 and 2.2.1:
# limayaml FillDefault; hostagent and portfwd forwardingAddresses;
# Corrections 3.31). With an address, TAK's two ports and the gateway's,
# published on the VM's 127.0.0.1, are forwarded to that address alone.
# Always, nothing the VM opens on 0.0.0.0 is forwarded at all, so Colima's
# own rule to every interface of the Mac never applies; any other port on
# the VM's 127.0.0.1 reaches the Mac's 127.0.0.1 only (Colima's rule).
write_rule() { # [address]
    {
        echo "# PET's Mac kit (D87, 1): written by pet-mac.sh, read by Lima at each start."
        echo "portForwards:"
        for p in ${1:+$PORTS}; do
            printf -- '- guestIP: "127.0.0.1"\n  guestPort: %s\n  hostIP: "%s"\n  hostPort: %s\n  proto: tcp\n' "$p" "$1" "$p"
        done
        printf -- '- guestIP: "0.0.0.0"\n  guestIPMustBeZero: true\n  guestPortRange: [1, 65535]\n  proto: any\n  ignore: true\n'
    } > "$RULE.new"
    mv -f "$RULE.new" "$RULE"
}

# The kit's folder is mounted in the VM; with "secrets" (up), ~/pet-secrets
# too, which up.sh and ledger.sh copy into Docker's volumes. Both are
# read-only: nothing on the Mac writes to either (D89, a and b).
mounts() { # [secrets]
    echo "--mount $KIT${1:+ --mount $PET_SECRETS_DIR}"
}

# With "secrets": the key set's manifest, so a new ~/pet-secrets (sh pet-mac.sh
# secrets) restarts the VM at up, which then mounts the new folder.
secrets_mark() { [ -z "${1:-}" ] || shasum -a 256 "$PET_SECRETS_DIR/SHA256SUMS" 2>/dev/null | cut -d' ' -f1; }

try_start() { # [secrets]
    say "INFO starting Colima: $VM_CPUS processors, $VM_MEM_GIB GiB, a $VM_DISK_GIB GiB disk (this takes a few minutes)"
    # --ssh-config=false: by default Colima writes into ~/.ssh/config
    colima start --vm-type vz --arch "$VM_ARCH" --runtime docker \
        --cpu "$VM_CPUS" --memory "$VM_MEM_GIB" --disk "$VM_DISK_GIB" \
        --disk-image "$FILES/$VM_IMAGE" $(mounts ${1:-}) --ssh-config=false >>"$ST/colima.log" 2>&1 || return 1
    # What the running VM was started with: up restarts it if that differs.
    { cat "$RULE"; mounts ${1:-}; secrets_mark ${1:-}; } > "$ST/vm-started-with"
}

load_images() {
    while read -r name digest file; do
        case $name in "" | \#*) continue ;; esac
        # </dev/null: nothing in the loop may read the list it is reading
        if docker image inspect "$name@$digest" </dev/null >/dev/null 2>&1; then
            ok "base image $name@$(echo "$digest" | cut -c1-19)... already loaded"
            continue
        fi
        if docker load -i "$KIT/images/$file" </dev/null >>"$ST/docker-load.log" 2>&1 &&
                docker image inspect "$name@$digest" </dev/null >/dev/null 2>&1; then
            ok "base image loaded from images/$file, at its pinned digest"
        else
            bad "base image $name from images/$file: see state/docker-load.log"
        fi
    done < "$KIT/images/images.txt"
}

# The ledger images (D88, a), each confirmed by the digest of its
# linux/<arch> manifest, recorded in the kit when it was made: not by the
# image ID, which every build's attestation changes (Corrections 3.30).
# The kit carries both architectures' (D103, b): this Mac's are the lines
# whose tag ends in its own, -arm64 or -amd64.
ledger_digest() { # tag
    docker image inspect --platform "$PET_MAC_PLATFORM" -f '{{.Descriptor.Digest}}' "$1" </dev/null 2>/dev/null
}

ledger_lines() {
    while read -r ref digest file; do
        case $ref in *-"$IMG_ARCH") echo "$ref $digest $file" ;; esac
    done < "$KIT/images/ledger-images.txt"
}

load_ledger_images() {
    [ -n "$(ledger_lines)" ] || { bad "images/ledger-images.txt names no $IMG_ARCH image"; return; }
    ledger_lines > "$ST/ledger-images-$IMG_ARCH.txt"
    while read -r ref digest file; do
        short=$(echo "$digest" | cut -c1-19)
        if [ "$(ledger_digest "$ref")" = "$digest" ]; then
            ok "ledger image $ref already loaded, its $IMG_ARCH manifest $short... as recorded"
            continue
        fi
        docker load -i "$KIT/images/$file" </dev/null >>"$ST/docker-load.log" 2>&1
        got=$(ledger_digest "$ref")
        if [ "$got" = "$digest" ]; then
            ok "ledger image $ref loaded from images/$file, its $IMG_ARCH manifest $short... as recorded"
        else
            bad "ledger image $ref from images/$file: manifest ${got:-none}, recorded $digest"
        fi
    done < "$ST/ledger-images-$IMG_ARCH.txt"
}

# --- build-tak, status, stop -----------------------------------------------

# D119: the package's four tak.gov files, each by the name and SHA-256 the
# kit's mac.env gives (the guide's 4.7), before the build reads them.
tak_files_ok() {
    for k in CORE_DEB DB_DEB GPG_KEY DEB_POLICY; do
        name=$(sed -n "s/^PET_TAK_$k=//p" "$KIT/deploy/hosts/mac.env")
        want=$(sed -n "s/^PET_TAK_${k}_SHA256=//p" "$KIT/deploy/hosts/mac.env")
        f=$PET_TAK_DIR/$name
        if [ ! -f "$f" ]; then
            bad "no $f: the package's tak-server folder: unzip the package in ~/Downloads (the guide, section 4.2)"
            return 1
        fi
        if [ "$(sha_of "$f")" != "$want" ]; then
            bad "$f does not match its SHA-256 (the guide, section 4.7): unzip the package again (4.2)"
            return 1
        fi
        ok "$name: the package's, its SHA-256 as the guide lists (4.7)"
    done
}

build_tak() {
    begin build-tak
    use_path
    colima_running || { bad "the kit's VM is not running: 'sh pet-mac.sh start' first"; finish; }
    tak_files_ok || finish
    if sh "$KIT/deploy/scripts/up.sh" mac --build-only >"$ST/build-tak.log" 2>&1; then
        ok "TAK's two images built with no network (state/build-tak.log)"
        docker image ls --format '{{.Repository}}:{{.Tag}} {{.ID}}' | grep '^pet/' | while read -r l; do info "$l"; done
    else
        bad "the TAK build: $(grep -m1 'PET:' "$ST/build-tak.log" || tail -n 1 "$ST/build-tak.log")"
    fi
    finish
}

status() {
    begin status
    use_path
    if colima_running; then
        ok "Colima's VM is running"
        docker ps --format '{{.Names}} {{.Status}}' 2>&1 | while read -r l; do info "container $l"; done
    else
        info "Colima's VM is not running"
    fi
    colima status 2>&1 | while read -r l; do info "$l"; done
    finish
}

stop() {
    begin stop
    use_path
    colima_running && down_groups
    phone_off
    if colima stop >>"$ST/colima.log" 2>&1; then ok "Colima's VM stopped"; else bad "colima stop: see state/colima.log"; fi
    finish
}

# --- up, down (D87; D88, b; D111) -------------------------------------------

# This Mac's IPv4 addresses, as ifconfig lists them.
mac_addresses() {
    ifconfig 2>/dev/null | awk '$1 == "inet" {print $2}' | tr '\n' ' '
}

# D89, 3; D111: ~/pet-secrets holds the package's key set with a manifest of
# each file's SHA-256 (deploy/ca/make_key_set.py on the PC; sh pet-mac.sh
# secrets copies it), checked before anything in it is used; and nothing
# beside the listed files. D105, 2: Finder writes
# .DS_Store and ._* files into folders it opens, the stick's among them;
# they are removed first, so none is checked, copied into TAK's volume or
# read as a phone's certificate (up.sh registers each phones/*.pem).
secrets_as_listed() {
    if [ ! -f "$PET_SECRETS_DIR/SHA256SUMS" ]; then
        bad "no ~/pet-secrets/SHA256SUMS: 'sh pet-mac.sh secrets' copies the key set into it (the guide, section 4)"
        return 1
    fi
    f=$(find "$PET_SECRETS_DIR" -type f \( -name .DS_Store -o -name '._*' \) | grep -c .)
    if [ "$f" -gt 0 ]; then
        find "$PET_SECRETS_DIR" -type f \( -name .DS_Store -o -name '._*' \) -exec rm -f {} +
        left=$(find "$PET_SECRETS_DIR" -type f \( -name .DS_Store -o -name '._*' \) | grep -c .)
        if [ "$left" -gt 0 ]; then
            bad "~/pet-secrets: $left of Finder's .DS_Store or ._ files could not be removed"
            return 1
        fi
        info "removed $f of Finder's own files (.DS_Store, ._*) from ~/pet-secrets, before its check (D105, 2)"
    fi
    if ! (cd "$PET_SECRETS_DIR" && shasum -a 256 -c SHA256SUMS) >"$ST/secrets-check.txt" 2>&1; then
        bad "~/pet-secrets differs from its manifest: $(grep -v ': OK$' "$ST/secrets-check.txt" | head -n 3 | tr '\n' ' '): 'sh pet-mac.sh secrets' again"
        return 1
    fi
    sed 's/^[0-9a-f]*  //' "$PET_SECRETS_DIR/SHA256SUMS" > "$ST/secrets-listed.txt"
    l=$(cd "$PET_SECRETS_DIR" && find . -type f ! -name SHA256SUMS |
        sed 's#^\./##' | grep -vxF -f "$ST/secrets-listed.txt" | head -n 3 | tr '\n' ' ')
    if [ -n "$l" ]; then
        bad "~/pet-secrets holds files its manifest does not list: ${l% }: 'sh pet-mac.sh secrets' again"
        return 1
    fi
    ok "~/pet-secrets matches its manifest, $(grep -c . "$ST/secrets-listed.txt") files, and holds nothing else (D89)"
}

# Everything up needs, checked before anything starts: the host settings
# file and its address, one of this Mac's; the key set's secrets (D111).
up_ready() {
    secrets_as_listed || return 1
    if [ ! -f "$PET_SECRETS_DIR/hosts/mac.env" ]; then
        bad "no ~/pet-secrets/hosts/mac.env: 'sh pet-mac.sh secrets' again (the key set holds it)"
        return 1
    fi
    a=$(sh "$KIT/deploy/scripts/host-addr.sh" mac 2>&1) || {
        bad "~/pet-secrets/hosts/mac.env: $(echo "$a" | tail -n 1 | sed 's/^PET: //')"
        return 1
    }
    set -- $a
    addr=$1
    cert=$3
    # 127.0.0.1: the phone on a USB cable, through adb reverse (D103, a):
    # nothing then listens on any network interface of this Mac.
    case $addr in
        127.0.0.1) ;;
        127.* | *[!0-9.]*) bad "PET_BIND_ADDR $addr is not 127.0.0.1 (the phone by USB) nor an IPv4 address on the demo network"; return 1 ;;
    esac
    [ "$2" = 127.0.0.1 ] || { bad "PET_PUBLISH_ADDR is $2, not the VM's 127.0.0.1 (deploy/hosts/mac.env)"; return 1; }
    mine=$(mac_addresses)
    case " $mine " in
        *" $addr "*) ;;
        *) bad "$addr is not one of this Mac's addresses (${mine% }): is the Mac on the demo network?"; return 1 ;;
    esac
    if [ "$addr" = 127.0.0.1 ]; then
        ok "127.0.0.1: the phone on a USB cable, through adb reverse ('sh pet-mac.sh phone'); nothing listens on any network (D103, a)"
    else
        ok "$addr is one of this Mac's addresses (D87, 1)"
    fi
    missing=
    for f in secrets.env ca/ca.pem tls/mac/server.pem tls/mac/server.key tak/mac/files/ca.pem "tak/mac/files/$cert.jks"; do
        [ -f "$PET_SECRETS_DIR/$f" ] || missing="$missing $f"
    done
    # All three made on the PC (D89, a), so nothing is made, or written, here.
    for k in PET_GATEWAY_PHONE_KEYS PET_TAK_DB_PASSWORD PET_TAK_DB_ADMIN_PASSWORD; do
        grep -q "^$k=." "$PET_SECRETS_DIR/secrets.env" 2>/dev/null || missing="$missing $k(secrets.env)"
    done
    if [ -n "$missing" ]; then
        bad "not in ~/pet-secrets (the key set holds them: 'sh pet-mac.sh secrets'):$missing"
        return 1
    fi
    if [ -e "$PET_SECRETS_DIR/ca/ca.key" ] || grep -q '^PET_CA_KEY_PASSPHRASE=' "$PET_SECRETS_DIR/secrets.env"; then
        bad "the demo CA's key or its passphrase is in ~/pet-secrets: it must not be; do not use the package: stop here, and report it with the kit's report"
        return 1
    fi
    ok "the secrets are in ~/pet-secrets: the certificate for $cert and its key, TAK's stores, the demo CA's certificate, the gateway key"
}

# Lima's forwards on this Mac, as lsof sees them: each of TAK's two ports
# and the gateway's on the address alone, and nothing of the VM's on every
# interface (D87, 1).
forwards() { # address
    for p in $PORTS; do
        i=0
        while :; do
            l=$(lsof -nP -iTCP:"$p" -sTCP:LISTEN 2>/dev/null | awk 'NR > 1 {print $9}' | sort -u | tr '\n' ' ')
            [ -n "$l" ] || [ "$i" -ge "$FWD_WAIT" ] && break
            sleep 5
            i=$((i + 5))
        done
        if [ "$l" = "$1:$p " ]; then
            ok "port $p: forwarded to $1:$p only"
        elif [ -z "$l" ]; then
            bad "port $p: nothing listens for it on this Mac after $FWD_WAIT s"
        else
            bad "port $p: listening on ${l% }, not on $1:$p only"
        fi
    done
    l=$(lsof -nP -iTCP -sTCP:LISTEN 2>/dev/null |
        awk 'NR > 1 && ($1 == "ssh" || $1 ~ /^limactl/) && $9 ~ /^\*:/ {print $9}' | sort -u | tr '\n' ' ')
    if [ -z "$l" ]; then ok "nothing of the VM's listens on every interface of this Mac"; else
        bad "the VM's ports on every interface of this Mac: ${l% }"; fi
}

up() {
    begin up
    [ -s "$ST/sizes.env" ] && [ -s "$ST/lima-version" ] || { bad "run 'sh pet-mac.sh check' and 'start' first"; finish; }
    . "$ST/sizes.env"
    use_path
    up_ready || finish
    # The VM: the rule for this address, ~/pet-secrets mounted read-only.
    # Lima reads the rule only when the VM starts, so a VM started otherwise
    # restarts.
    write_rule "$addr"
    if colima_running && [ "$({ cat "$RULE"; mounts secrets; secrets_mark secrets; })" = "$(cat "$ST/vm-started-with" 2>/dev/null)" ]; then
        ok "Colima's VM is running with the rule for $addr and ~/pet-secrets mounted read-only"
    else
        if colima_running; then
            info "restarting Colima's VM, so Lima reads the rule for $addr and mounts ~/pet-secrets"
            colima stop >>"$ST/colima.log" 2>&1 || { bad "colima stop: see state/colima.log"; finish; }
        fi
        if try_start secrets; then
            ok "Colima's VM started with the rule for $addr and ~/pet-secrets mounted read-only"
        else
            bad "Colima did not start: see state/colima.log"
            finish
        fi
    fi
    ledger_lines > "$ST/ledger-images-$IMG_ARCH.txt"
    [ -s "$ST/ledger-images-$IMG_ARCH.txt" ] || { bad "images/ledger-images.txt names no $IMG_ARCH image"; finish; }
    while read -r ref digest file; do
        [ "$(ledger_digest "$ref")" = "$digest" ] ||
            { bad "ledger image $ref is not loaded as recorded: 'sh pet-mac.sh start' first"; finish; }
    done < "$ST/ledger-images-$IMG_ARCH.txt"
    ok "the ledger images are loaded, each at its recorded manifest"
    # TAK, then the chain and the gateway (deploy/scripts; logs in state/).
    if sh "$KIT/deploy/scripts/up.sh" mac >"$ST/up-tak.log" 2>&1; then
        ok "TAK Server is up (state/up-tak.log)"
    else
        bad "TAK: $(grep -m1 'PET:' "$ST/up-tak.log" || tail -n 1 "$ST/up-tak.log")"
        finish
    fi
    if sh "$KIT/deploy/scripts/ledger.sh" mac up >"$ST/up-ledger.log" 2>&1; then
        ok "the chain and the gateway are up (state/up-ledger.log)"
    else
        bad "the ledger group: $(grep -m1 'PET:' "$ST/up-ledger.log" || tail -n 1 "$ST/up-ledger.log")"
        finish
    fi
    forwards "$addr"
    # The groups' own reports, each in state/.
    if sh "$KIT/deploy/scripts/check.sh" mac >"$ST/up-check-tak.log" 2>&1; then r=ok; else r=bad; fi
    $r "TAK's check: $(tail -n 1 "$ST/up-check-tak.log" | sed 's/^PET check: //') (state/up-check-tak.log)"
    if sh "$KIT/deploy/scripts/ledger.sh" mac check >"$ST/up-check-ledger.log" 2>&1; then r=ok; else r=bad; fi
    $r "the ledger check: $(tail -n 1 "$ST/up-check-ledger.log" | sed 's/^PET ledger check: //') (state/up-check-ledger.log)"
    info "the dashboard, in this Mac's own browser: http://127.0.0.1:5480/dashboard (D102, 1)"
    [ "$addr" != 127.0.0.1 ] || info "the phone: its cable in, then 'sh pet-mac.sh phone' (D103, a)"
    finish
}

# TAK and the ledger group stopped, if any of their containers exist (so
# nothing is made in ~/pet-secrets before it is copied); their volumes are
# kept. down.sh and ledger.sh down publish nothing, so they run without the
# address, as a build does (PET_FOR_BUILD). Then the rule names no address.
down_groups() {
    # Every compose project in the kit's own VM is PET's (pet-tak, pet-ledger).
    if [ -n "$(docker ps -aq --filter label=com.docker.compose.project 2>/dev/null)" ]; then
        if PET_FOR_BUILD=1 sh "$KIT/deploy/scripts/down.sh" mac >>"$ST/down.log" 2>&1 &&
                PET_FOR_BUILD=1 sh "$KIT/deploy/scripts/ledger.sh" mac down >>"$ST/down.log" 2>&1; then
            ok "TAK and the ledger group stopped; their volumes kept (state/down.log)"
        else
            bad "stopping TAK or the ledger group: see state/down.log"
        fi
    fi
    write_rule
    info "the kit's Lima rule names no address: from the VM's next start nothing reaches the demo network"
}

down() {
    begin down
    use_path
    if colima_running; then down_groups; else write_rule; info "Colima's VM is not running"; fi
    phone_off
    finish
}

# --- the device: an Android phone on a USB cable (D103, a; D111) ----------
# Each step below is safe to run again from the start, and running it again
# is the way to recover. Lines marked [PHONE] are said before they act on
# the phone. Nothing here prints the phone's serial number, a position or a
# key into a report.

# The Android devices adb sees, as "<serial> <state>" lines.
adb_devices() {
    "$ADB" devices </dev/null 2>/dev/null | awk 'NR > 1 && NF >= 2 {print $1, $2}'
}

# adb: the user's own Platform-Tools, the version the guide pins.
adb_ready() {
    if [ ! -x "$ADB" ]; then
        bad "no adb at $ADB: unpack Google's Platform-Tools $ADB_PINNED in ~/Downloads (the guide)"
        return 1
    fi
    r=$("$ADB" version </dev/null 2>&1)
    v=$(echo "$r" | sed -n 's/^Version \([0-9][0-9.]*\).*/\1/p' | head -n 1)
    if [ -z "$v" ]; then bad "adb will not run: $(echo "$r" | head -n 1)"; return 1; fi
    if [ "$v" = "$ADB_PINNED" ]; then ok "adb: Platform-Tools $v, the version the guide pins"; else
        warn "adb: Platform-Tools $v, not $ADB_PINNED as the guide pins (it may still work)"; fi
}

# Exactly one device, allowed: DEV (its serial, never in a report), MODEL,
# ANDV (its Android version) and SDK (its API level).
one_device() {
    adb_devices > "$ST/adb-devices.txt"
    total=$(grep -c . "$ST/adb-devices.txt")
    if [ "$total" -eq 0 ]; then
        bad "no phone: plug it in with its cable, unlock it, and check that USB debugging is on"
        return 1
    elif [ "$total" -gt 1 ]; then
        bad "$total Android devices are attached: unplug all but the phone (and close any emulator)"
        return 1
    fi
    set -- $(cat "$ST/adb-devices.txt")
    DEV=$1
    case $2 in
        device) ;;
        unauthorized) bad "the phone has not allowed this Mac yet: unlock it, tap Allow on \"Allow USB debugging?\" (with \"Always allow from this computer\" ticked), then run this again"
            return 1 ;;
        *) bad "the phone is $2 to adb: unplug it, plug it in again, unlock it, then run this again"
            return 1 ;;
    esac
    MODEL=$(A shell getprop ro.product.model)
    ANDV=$(A shell getprop ro.build.version.release)
    SDK=$(A shell getprop ro.build.version.sdk)
    case $SDK in "" | *[!0-9]*) SDK=0 ;; esac
    ok "one phone attached and allowed: ${MODEL:-its model not read}, Android ${ANDV:-not read}"
}

# ATAK 5.8 stops at its start on Android 7 (BouncyCastle in it needs API 26:
# Corrections 3.56), although it declares Android 6.0.
android_ok() {
    [ "$SDK" -ge 26 ] && return 0
    bad "Android ${ANDV:-?} (API $SDK): ATAK 5.8 needs Android 8.0 or newer; it stops at its start on older Android (the guide, section 3)"
    return 1
}

# adb on that device, its output without Android's carriage returns.
A() { "$ADB" -s "$DEV" "$@" </dev/null 2>/dev/null | tr -d '\r'; }
# A command's own exit status on the device (adb's shell protocol carries it).
S() { "$ADB" -s "$DEV" shell "$@" </dev/null >/dev/null 2>&1; }
installed() { A shell pm list packages "$1" | grep -qx "package:$1"; }
version_of() { A shell dumpsys package "$1" | sed -n 's/^ *versionName=//p' | head -n 1; }
sha_of() { shasum -a 256 "$1" 2>/dev/null | cut -d' ' -f1; }
# A file on the device, read back through adb as it is.
device_sha() { "$ADB" -s "$DEV" exec-out cat "$1" </dev/null 2>/dev/null | shasum -a 256 | cut -d' ' -f1; }
atak_running() { [ -n "$(A shell pidof "$ATAK_PKG")" ]; }

# One line from the keyboard: empty for Enter; at the end of the input (no
# one at the keyboard), "s", to stop.
ask() { # question
    say "ASK  $1"
    if read -r ans; then :; else ans=s; fi
    ans=$(echo "$ans" | tr 'A-Z' 'a-z' | tr -d ' ')
    say "     your answer: ${ans:-Enter}"
}

wait_s() { # seconds, what for
    info "$2: $1 s"
    $SLEEP "$1"
}

# The package's own folders, each against its SHA256SUMS.
pkg_folder() { # sub-folder of the package
    d=$PKG_DIR/$1
    if [ ! -f "$d/SHA256SUMS" ]; then
        bad "no $d/SHA256SUMS: unzip the package in ~/Downloads (the guide, section 4)"
        return 1
    fi
    if (cd "$d" && shasum -a 256 -c SHA256SUMS) >"$ST/pkg-check.txt" 2>&1; then
        n=$(grep -c . "$d/SHA256SUMS")
        if [ "$n" -eq 1 ]; then ok "$1: its file matches its SHA256SUMS"; else
            ok "$1: every file matches its SHA256SUMS ($n files)"; fi
    else
        bad "$1 differs from its SHA256SUMS: $(grep -v ': OK$' "$ST/pkg-check.txt" | head -n 2 | tr '\n' ' '): unzip the package again"
        return 1
    fi
}

# What ATAK and the plugin are, said once: the tak.gov SDK build of ATAK
# (the only one that loads the plugin), and the plugin's build.
atak_note() { # its versionName
    case $1 in
        "5.8.0.6 (bf63dbe)"* | "5.8.0.5 (a306924)"*) ok "ATAK $1: the SDK build from tak.gov, which loads the plugin" ;;
        *) warn "ATAK $1 is not the tak.gov SDK build the guide names (5.8.0.6): the plugin may not load in it (the guide, section 5)" ;;
    esac
}

plugin_note() { # its versionName, or empty
    case $1 in
        *"($PLUGIN_BUILD)"*) ok "the plugin: $1, the build this package carries" ;;
        "") info "the plugin is not on the phone yet: 'sh pet-mac.sh plugin <its SHA-256>'" ;;
        *) info "the plugin on the phone: $1, not $PLUGIN_BUILD: 'sh pet-mac.sh plugin <its SHA-256>' updates it" ;;
    esac
}

load_note() {
    say "Then turn the plugin on in ATAK (ATAK unloads a plugin when it is updated):"
    say "  1. On the phone, open ATAK. If it asks whether to load Lingua Link Ledger: OK."
    say "  2. Otherwise: ATAK's menu (three lines, top right) > Settings > Tool Preferences >"
    say "     Package Management. Tick Lingua Link Ledger (it reads Not loaded), then Load."
    say "  3. The box reads Loaded. The plugin is in ATAK's menu, near the end: Lingua Link Ledger."
}

# --- secrets: the key set, from the package into ~/pet-secrets (D111)

# ~/pet-secrets holds exactly the key set's files: the same manifest, every
# file as listed, nothing else.
same_secrets() { # the key set's pet-secrets folder
    [ -f "$PET_SECRETS_DIR/SHA256SUMS" ] && cmp -s "$1/SHA256SUMS" "$PET_SECRETS_DIR/SHA256SUMS" || return 1
    (cd "$PET_SECRETS_DIR" && shasum -a 256 -c SHA256SUMS) >/dev/null 2>&1 || return 1
    n=$(cd "$PET_SECRETS_DIR" && find . -type f ! -name SHA256SUMS ! -name .DS_Store ! -name '._*' | grep -c .)
    [ "$n" -eq "$(grep -c . "$1/SHA256SUMS")" ]
}

secrets_cmd() { # [the key set's folder]
    begin secrets
    use_path
    set_dir=${1:-$PKG_DIR/$KEY_SET}
    src=$set_dir/pet-secrets
    if [ ! -f "$src/SHA256SUMS" ]; then
        bad "no $src/SHA256SUMS: unzip the package in ~/Downloads first (the guide, section 4)"
        finish
    fi
    if (cd "$src" && shasum -a 256 -c SHA256SUMS) >"$ST/secrets-source.txt" 2>&1; then
        ok "the key set's pet-secrets matches its SHA256SUMS ($(grep -c . "$src/SHA256SUMS") files)"
    else
        bad "the key set's pet-secrets differs from its SHA256SUMS: $(grep -v ': OK$' "$ST/secrets-source.txt" | head -n 2 | tr '\n' ' '): unzip the package again"
        finish
    fi
    if same_secrets "$src"; then
        ok "~/pet-secrets already holds exactly this key set: nothing copied"
    else
        if colima_running && [ -n "$(docker ps -q 2>/dev/null)" ]; then
            bad "the servers are running with the old ~/pet-secrets: 'sh pet-mac.sh down' first, then this again"
            finish
        fi
        new=$PET_SECRETS_DIR.new
        rm -rf "$new"
        mkdir -p "$new"
        chmod 700 "$new"
        # Only the files its manifest lists: nothing Finder adds comes along.
        sed 's/^[0-9a-f]*  //' "$src/SHA256SUMS" > "$ST/secrets-copy.txt"
        while read -r f; do
            mkdir -p "$new/$(dirname "$f")"
            cp "$src/$f" "$new/$f"
        done < "$ST/secrets-copy.txt"
        cp "$src/SHA256SUMS" "$new/SHA256SUMS"
        if ! (cd "$new" && shasum -a 256 -c SHA256SUMS) >/dev/null 2>&1; then
            rm -rf "$new"
            bad "the copy in ~/pet-secrets.new did not match its manifest: nothing replaced; run this again"
            finish
        fi
        if [ -d "$PET_SECRETS_DIR" ]; then
            rm -rf "$PET_SECRETS_DIR"
            info "the previous ~/pet-secrets deleted, so only one copy of the secrets is on this Mac"
        fi
        mv "$new" "$PET_SECRETS_DIR"
        # ~/pet-secrets itself is yours alone (700): no one else on this Mac
        # can open anything in it. Inside it, the folders 755 and the files
        # 644, so TAK's own user in its container (uid 1491), which up.sh's
        # certs-to-volume.sh runs as, can read the certificates it is
        # given (with 600 it could not: Corrections 3.58).
        find "$PET_SECRETS_DIR" -type d -exec chmod 755 {} +
        find "$PET_SECRETS_DIR" -type f -exec chmod 644 {} +
        chmod 700 "$PET_SECRETS_DIR"
        ok "the key set copied into ~/pet-secrets: only the files its manifest lists, readable by you alone"
    fi
    secrets_as_listed || finish
    if [ -e "$PET_SECRETS_DIR/ca/ca.key" ] || grep -q '^PET_CA_KEY_PASSPHRASE=' "$PET_SECRETS_DIR/secrets.env"; then
        bad "the demo CA's key or its passphrase is in the key set: it must not be; do not use the package: stop here, and report it with the kit's report"
        finish
    fi
    if grep -q "^PET_GATEWAY_PHONE_KEYS=$DEVICE_NAME:[A-Za-z0-9]\{16,\}" "$PET_SECRETS_DIR/secrets.env"; then
        ok "the gateway key for $DEVICE_NAME is in ~/pet-secrets (never shown)"
    else
        bad "no gateway key for $DEVICE_NAME in the key set: unzip the package again"
    fi
    info "the key set: $(basename "$set_dir"); in PET's reports this Mac is \"mac\", your phone \"$DEVICE_NAME\""
    finish
}

# --- device: what is on the phone (reads only)

device_cmd() {
    begin device
    PATH=$SYSPATH
    export PATH
    adb_ready || finish
    one_device || finish
    [ "$SDK" -ge 26 ] || warn "Android ${ANDV:-?} (API $SDK): ATAK 5.8 needs Android 8.0 or newer (the guide, section 3)"
    if installed "$ATAK_PKG"; then atak_note "$(version_of "$ATAK_PKG")"; else
        info "ATAK is not on the phone: 'sh pet-mac.sh atak' (the guide, section 5)"; fi
    if installed "$PLUGIN_PKG"; then plugin_note "$(version_of "$PLUGIN_PKG")"; else plugin_note ""; fi
    info "the phone's Location: $(location_state); its Wi-Fi: $(wifi_state) (read only)"
    finish
}

# --- atak: ATAK on a phone that has none, from the package's tak.gov file (D119)

atak_cmd() { # [atak.apk]
    begin atak
    PATH=$SYSPATH
    export PATH
    adb_ready || finish
    one_device || finish
    android_ok || finish
    if installed "$ATAK_PKG"; then
        v=$(version_of "$ATAK_PKG")
        ok "ATAK is already on the phone ($v): nothing installed (keep it as it is)"
        atak_note "$v"
        finish
    fi
    apk=${1:-$ATAK_APK}
    if [ ! -f "$apk" ]; then
        bad "no $apk: the package's atak/atak.apk: unzip the package in ~/Downloads (the guide, section 4.2)"
        finish
    fi
    h=$(sha_of "$apk")
    case $h in
        "$ATAK_5806_SHA256") ok "atak.apk is tak.gov's ATAK-CIV 5.8.0.6 SDK build, by its SHA-256" ;;
        "$ATAK_5805_SHA256") ok "atak.apk is tak.gov's ATAK-CIV 5.8.0.5 SDK build, by its SHA-256" ;;
        *) bad "refused: $apk is not tak.gov's SDK atak.apk (its SHA-256 is $h): do not install it; unzip the package again (the guide, section 4.2)"
           finish ;;
    esac
    info "[PHONE] installing ATAK (about 390 MB, a minute or two; the phone may ask to allow it: Install, or More details > Install anyway)"
    r=$("$ADB" -s "$DEV" install "$apk" </dev/null 2>&1 | tr -d '\r')
    echo "$r" >> "$ST/adb.log"
    case $r in
        *Success*) ok "ATAK installed" ;;
        *) bad "ATAK did not install: $(echo "$r" | grep -o 'INSTALL_[A-Z_]*\|Failure.*' | head -n 1) (the guide, section 10)"
           finish ;;
    esac
    atak_note "$(version_of "$ATAK_PKG")"
    say "Next, on the phone: open ATAK and allow what it asks (the guide, section 5)."
    finish
}

# --- plugin: installed or updated, only if it is the build the user was sent

plugin_cmd() { # the SHA-256 the user was sent separately
    begin plugin
    PATH=$SYSPATH
    export PATH
    want=$(echo "${1:-}" | tr -d ' ' | tr 'A-F' 'a-f')
    case $want in
        *[!0-9a-f]* | "") want=bad ;;
    esac
    if [ "${#want}" -ne 64 ]; then
        bad "give the plugin's SHA-256 that you were sent separately: sh pet-mac.sh plugin <its 64 letters and digits>"
        finish
    fi
    set -- "$PKG_DIR"/ATAK-Plugin-lingualinkledger-*.apk
    if [ $# -ne 1 ] || [ ! -f "$1" ]; then
        bad "the package folder $PKG_DIR has no plugin APK, or more than one: unzip the package again"
        finish
    fi
    apk=$1
    h=$(sha_of "$apk")
    if [ "$h" != "$want" ]; then
        bad "refused: the plugin's SHA-256 is $h, not the one you were sent: do not install it; if you typed it exactly, stop here, and report it with the kit's report"
        finish
    fi
    ok "the plugin's SHA-256 is the one you were sent: $(basename "$apk")"
    adb_ready || finish
    one_device || finish
    android_ok || finish
    if ! installed "$ATAK_PKG"; then
        bad "ATAK is not on the phone: 'sh pet-mac.sh atak' first (the guide, section 5)"
        finish
    fi
    atak_note "$(version_of "$ATAK_PKG")"
    cur=
    installed "$PLUGIN_PKG" && cur=$(version_of "$PLUGIN_PKG")
    case $cur in
        *"($PLUGIN_BUILD)"*)
            ok "the plugin on the phone is already $PLUGIN_BUILD ($cur): nothing installed"
            load_note
            finish ;;
        "") info "no plugin on the phone yet: installing $PLUGIN_BUILD" ;;
        *) info "the plugin on the phone is $cur: updating it to $PLUGIN_BUILD (its records stay on the phone)" ;;
    esac
    info "[PHONE] installing the plugin (if the phone shows Play Protect: More details > Install anyway)"
    r=$("$ADB" -s "$DEV" install -r "$apk" </dev/null 2>&1 | tr -d '\r')
    echo "$r" >> "$ST/adb.log"
    case $r in
        *Success*) ;;
        *) bad "the plugin did not install: $(echo "$r" | grep -o 'INSTALL_[A-Z_]*\|Failure.*' | head -n 1) (the guide, section 10)"
           finish ;;
    esac
    v=$(version_of "$PLUGIN_PKG")
    case $v in
        *"($PLUGIN_BUILD)"*) ok "the plugin is installed: $v" ;;
        *) bad "the plugin on the phone reads ${v:-nothing} after the install, not $PLUGIN_BUILD"; finish ;;
    esac
    load_note
    finish
}

# --- maps: the two USGS map sources, into ATAK's folder for them

maps_cmd() {
    begin maps
    PATH=$SYSPATH
    export PATH
    pkg_folder PET-maps || finish
    adb_ready || finish
    one_device || finish
    if ! installed "$ATAK_PKG"; then
        bad "ATAK is not on the phone: 'sh pet-mac.sh atak' first"
        finish
    fi
    dest=/sdcard/atak/imagery/mobile/mapsources
    info "[PHONE] copying USGS-Imagery.xml and USGS-Topo.xml into $dest"
    A shell mkdir -p "$dest" >/dev/null
    for f in $MAP_SOURCES; do
        "$ADB" -s "$DEV" push "$PKG_DIR/PET-maps/$f" "$dest/$f" </dev/null >>"$ST/adb.log" 2>&1
        if [ "$(device_sha "$dest/$f")" = "$(sha_of "$PKG_DIR/PET-maps/$f")" ]; then
            ok "$f: on the phone, the same as the package's"
        else
            bad "$f: not on the phone as it is in the package: run this again"
        fi
    done
    say "ATAK reads them when it starts again ('sh pet-mac.sh phone' restarts it). Then download"
    say "your area's maps with ATAK's own Download map area (the guide, section 7)."
    finish
}

# --- package: the key set's connection package, imported by ATAK, and every
# copy then left on the phone deleted (D97)

ours_on_phone() { # every copy of the package's files under /sdcard/, by name
    A shell "find /sdcard/ -type f \\( -name 'PET-mac-$DEVICE_NAME*.zip' -o -name '$DEVICE_NAME*.p12' -o -name 'truststore-demo-ca*.p12' -o -name 'pet-mac.pref' \\) 2>/dev/null"
}

package_cmd() {
    begin package
    PATH=$SYSPATH
    export PATH
    pkg_folder "$KEY_SET/pet-device" || finish
    adb_ready || finish
    one_device || finish
    if ! installed "$ATAK_PKG"; then
        bad "ATAK is not on the phone: 'sh pet-mac.sh atak' first"
        finish
    fi
    # One package for every phone: ATAK reads its .p12 files with its own
    # crypto on Android 8.0 and newer. TAK's older format's truststore held no
    # certificate ATAK would trust (on Android 11: "Truststore invalid";
    # Corrections 3.57), so the key set no longer carries it.
    p=PET-mac-$DEVICE_NAME.zip
    info "Android ${ANDV:-?} (API $SDK): the connection package $p"
    remote=/sdcard/Download/$p
    info "[PHONE] copying $p into the phone's Download folder"
    A shell mkdir -p /sdcard/Download >/dev/null
    "$ADB" -s "$DEV" push "$PKG_DIR/$KEY_SET/pet-device/$p" "$remote" </dev/null >>"$ST/adb.log" 2>&1
    if [ "$(device_sha "$remote")" != "$(sha_of "$PKG_DIR/$KEY_SET/pet-device/$p")" ]; then
        A shell rm -f "$remote" >/dev/null
        bad "$p did not reach the phone as it is in the package: run this again"
        finish
    fi
    ok "$p is in the phone's Download folder, as it is in the package"
    say "On the phone, in ATAK:"
    say "  1. The first icon of ATAK's top bar (a box with an arrow into it): Select Import Type."
    say "  2. Local SD; open the Download folder, tick $p, then OK."
    say "  3. Suggested Import Strategy: Move. (\"connection refused\" for 127.0.0.1 is right for now.)"
    ask "Press Enter here once ATAK has imported it (or type s and Enter to stop):"
    # ATAK unpacks a connection package into atak/tools/datapackage/files/<uid>/
    # (the .p12 files and the .pref with both passwords; 3.40): proof that it
    # was imported, and its copy to delete.
    dirs=$(A shell "find /sdcard/atak/tools/datapackage/files/ -type f \\( -name '$DEVICE_NAME*.p12' -o -name 'pet-mac.pref' \\) 2>/dev/null" | sed 's#/[^/]*$##' | sort -u)
    if [ "$ans" = s ]; then
        # D97 even when stopped (3.62's fix, as the Windows kit's): an import
        # done before s leaves ATAK's unpacked copy, its .p12 files and their
        # passwords: deleted too.
        for d in $dirs; do A shell rm -rf "$d" >/dev/null; done
        A shell rm -f "$remote" >/dev/null
        if [ -n "$dirs" ]; then
            bad "stopped: the pushed copy and ATAK's unpacked copy deleted from the phone; run this again"
        else
            bad "stopped before the import: the pushed copy deleted from the phone; run this again"
        fi
        finish
    fi
    if [ -z "$dirs" ]; then
        A shell rm -f "$remote" >/dev/null
        bad "ATAK has not imported the package (no unpacked copy in atak/tools/datapackage/files): the pushed copy deleted; run this again, and import it in ATAK when asked"
        finish
    fi
    ok "ATAK has imported the package (its unpacked copy found)"
    info "[PHONE] deleting every copy ATAK and the kit left on the phone (D97)"
    for d in $dirs; do A shell rm -rf "$d" >/dev/null; done
    A shell rm -f "$remote" >/dev/null
    for f in $(ours_on_phone); do
        case $f in
            */config/prefs/pet-mac.pref)
                # ATAK's own working copy: kept, unless it still holds the passwords.
                if S grep -q Password0 "$f"; then A shell rm -f "$f" >/dev/null; fi ;;
            *) A shell rm -f "$f" >/dev/null ;;
        esac
    done
    left=$(ours_on_phone | while read -r f; do
        case $f in */config/prefs/pet-mac.pref) S grep -q Password0 "$f" && echo "$f" ;; *) echo "$f" ;; esac
    done)
    if [ -z "$left" ]; then
        ok "no copy of the package, its .p12 files or its passwords is left in the phone's storage (D97)"
    else
        bad "still on the phone after deleting: $(echo "$left" | tr '\n' ' '): run this again"
        finish
    fi
    say "In ATAK, Settings > Network Preferences > TAK Servers now lists PET mac (not connected"
    say "until the servers run and 'sh pet-mac.sh phone' links the phone). Next: 'sh pet-mac.sh key'."
    finish
}

# --- key: the phone's gateway key, typed into the plugin by adb (D111)

device_key() {
    sed -n 's/^PET_GATEWAY_PHONE_KEYS=//p' "$PET_SECRETS_DIR/secrets.env" 2>/dev/null |
        tr ',' '\n' | sed -n "s/^$DEVICE_NAME://p" | head -n 1
}

key_cmd() { # [show]
    begin key
    PATH=$SYSPATH
    export PATH
    k=$(device_key)
    case $k in
        "") bad "no key for $DEVICE_NAME in ~/pet-secrets: 'sh pet-mac.sh secrets' first"; finish ;;
        *[!A-Za-z0-9]*) bad "the key in ~/pet-secrets is not only letters and digits: 'sh pet-mac.sh secrets' again"; finish ;;
    esac
    if [ "${1:-}" = show ]; then
        info "the key is shown below on this screen only, at your request: not in this report, nor written anywhere"
        printf '\n    the key for %s:   %s\n\n' "$DEVICE_NAME" "$k"
        ask "Type it into the plugin's Type key box, tap Save, then press Enter here: the screen is then cleared."
        printf '\033[2J\033[3J\033[H'
        ok "the screen and Terminal's scrollback cleared"
        finish
    fi
    adb_ready || finish
    one_device || finish
    if ! installed "$PLUGIN_PKG"; then
        bad "the plugin is not on the phone: 'sh pet-mac.sh plugin <its SHA-256>' first"
        finish
    fi
    say "On the phone, in ATAK: the menu (three lines) > Lingua Link Ledger. At the top of its"
    say "pane tap Settings, then Type key. Tap the box, so that the keyboard opens."
    ask "Press Enter here once the box is open with the keyboard showing (or type s and Enter to stop):"
    if [ "$ans" = s ]; then bad "stopped: nothing typed"; finish; fi
    info "[PHONE] typing the key into the box ($(printf '%s' "$k" | wc -c | tr -d ' ') letters and digits; never written in a report)"
    if "$ADB" -s "$DEV" shell input text "$k" </dev/null >/dev/null 2>&1; then
        ok "the key typed into the phone's box by adb"
    else
        bad "adb could not type into the phone: run this again, or 'sh pet-mac.sh key show' to type it yourself"
        finish
    fi
    say "On the phone: tap Save. The plugin says: This phone's key is saved."
    ask "Did it say so? (y or n)"
    case $ans in
        y | yes) ok "the plugin has saved the key" ;;
        *) bad "the key was not saved: run this again; or 'sh pet-mac.sh key show' shows it, for you to type" ;;
    esac
    finish
}

# --- phone: the start-up order that works (Corrections 3.52), the position
# from the phone's own Location and Wi-Fi, and the no-fix (0, 0) check

location_state() { # on, off or unknown; read only
    a=$(A shell cmd location is-location-enabled)
    case $a in true) echo on; return ;; false) echo off; return ;; esac
    b=$(A shell settings get secure location_mode)
    case $b in 0) echo off; return ;; [1-9]) echo on; return ;; esac
    c=$(A shell settings get secure location_providers_allowed)
    case $c in *gps* | *network*) echo on ;; "" | null) echo unknown ;; *) echo off ;; esac
}

wifi_state() { # on, off or unknown; read only
    a=$(A shell settings get global wifi_on)
    case $a in 1 | 2) echo on; return ;; 0) echo off; return ;; esac
    case $(A shell cmd wifi status) in *"Wifi is enabled"*) echo on ;; *"Wifi is disabled"*) echo off ;; *) echo unknown ;; esac
}

links() { # the phone's reverse links, by port: "5443 8089 8443"
    A reverse --list | sed -n 's/.*tcp:\([0-9]*\) tcp:[0-9]*.*/\1/p' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//'
}

stop_atak() {
    for i in 1 2; do
        A shell am force-stop "$ATAK_PKG" >/dev/null
        for k in 1 2 3 4 5; do
            $SLEEP 1
            atak_running || return 0
        done
    done
    return 1
}

link() { # port [retry]: with retry, "Address already in use" (ATAK holds
    # the port) force-stops ATAK again and tries again, three times at most
    i=1
    while [ "$i" -le 3 ]; do
        r=$("$ADB" -s "$DEV" reverse "tcp:$1" "tcp:$1" </dev/null 2>&1)
        rc=$?
        r=$(echo "$r" | tr -d '\r')
        echo "reverse tcp:$1: $r" >> "$ST/adb.log"
        case $r in
            *"already in use"* | *"cannot bind"*)
                [ -n "${2:-}" ] && [ "$i" -lt 3 ] || return 1
                warn "port $1: \"Address already in use\": ATAK holds it (try $i of 3): force stopping ATAK again, then 10 s"
                stop_atak || return 1
                wait_s 10 "waiting for ATAK's old connections to close" ;;
            *rror*) return 1 ;;
            *) [ "$rc" -eq 0 ] && return 0; return 1 ;;
        esac
        i=$((i + 1))
    done
    return 1
}

# TAK Server's reports, in its own database, read only: never a position,
# only counts.
tak_sql() { docker exec -i -u postgres "$TAK_DB" psql -d cot -At -F ' ' -v ON_ERROR_STOP=1 2>/dev/null; }
report_mark() {
    r=$(echo 'select coalesce(max(id), 0) from cot_router;' | tak_sql) || return 1
    case $r in "" | *[!0-9]*) return 1 ;; esac
    echo "$r"
}
new_reports() { # mark: "<new reports> <of them, no-fix reports at (0, 0) or with no point>"
    echo "select count(*), count(*) filter (where event_pt is null or ST_Distance(event_pt::geography, ST_SetSRID(ST_MakePoint(0, 0), 4326)::geography) < 1000) from cot_router where id > $1;" | tak_sql
}
positions_count() { # TAK's reports that hold a real position
    echo "select count(*) from cot_router where event_pt is not null and ST_Distance(event_pt::geography, ST_SetSRID(ST_MakePoint(0, 0), 4326)::geography) >= 1000;" | tak_sql
}

stack_up() {
    n=$(docker ps --format '{{.Names}}' 2>/dev/null)
    for c in $TAK_DB pet-tak-takserver-1 pet-ledger-chain-1 pet-ledger-gateway-1 $DASHBOARD; do
        echo "$n" | grep -qx "$c" || return 1
    done
}

phone_halt() { # after a FAIL already said
    say "STOPPED: fix the cause, then run 'sh pet-mac.sh phone' again: it starts the phone part over (the guide, section 10)."
    finish
}

phone_stop() { # why: STOPPED, with what to do
    bad "$1"
    say "STOPPED: fix the cause, then run 'sh pet-mac.sh phone' again: it starts the phone part over (the guide, section 10)."
    finish
}

no_fix() { # what was seen
    "$ADB" -s "$DEV" reverse --remove tcp:8089 </dev/null >>"$ST/adb.log" 2>&1
    phone_stop "ATAK sent TAK Server a no-fix report ($1): it had no position yet. 8089 is unlinked. Wait until ATAK's box shows your position before you press Enter"
}

phone() {
    begin phone
    use_path
    adb_ready || phone_halt
    one_device || phone_halt
    android_ok || phone_halt
    if colima_running && stack_up; then
        ok "TAK Server, the chain and the gateway are running ('sh pet-mac.sh up')"
    else
        phone_stop "the servers are not running: 'sh pet-mac.sh up' first"
    fi
    installed "$ATAK_PKG" || phone_stop "ATAK is not on the phone: 'sh pet-mac.sh atak' first"
    if installed "$PLUGIN_PKG"; then plugin_note "$(version_of "$PLUGIN_PKG")"; else
        phone_stop "the plugin is not on the phone: 'sh pet-mac.sh plugin <its SHA-256>' first"; fi
    loc=$(location_state)
    wifi=$(wifi_state)
    [ "$loc" = on ] || phone_stop "the phone's Location is $loc: turn it on (ATAK takes the phone's position from Location and Wi-Fi)"
    [ "$wifi" = on ] || phone_stop "the phone's Wi-Fi is $wifi: turn it on (it helps Location find the phone indoors)"
    ok "the phone's Location and Wi-Fi are on (read only: the kit changes no phone setting)"

    info "[PHONE] removing any old links (adb reverse --remove-all)"
    "$ADB" -s "$DEV" reverse --remove-all </dev/null >>"$ST/adb.log" 2>&1
    [ -z "$(links)" ] || phone_stop "old links remain ($(links)): unplug the cable and plug it in again"
    info "[PHONE] force stopping ATAK (as Settings > Apps > ATAK > Force stop; a swipe does not stop it)"
    stop_atak || phone_stop "ATAK did not stop: on the phone, Settings > Apps > ATAK > Force stop"
    wait_s 10 "waiting for ATAK's old connections to close"
    info "[PHONE] linking 8443 and 5443 (not 8089 yet)"
    link 8443 retry || phone_stop "port 8443 could not be linked (ATAK may hold it)"
    link 5443 retry || phone_stop "port 5443 could not be linked: unplug the cable and plug it in again"
    [ "$(links)" = "5443 8443" ] || phone_stop "the links are not 8443 and 5443 alone: $(links)"
    ok "linked: 8443 and 5443"
    info "[PHONE] opening ATAK"
    A shell am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n "$ATAK_LAUNCH" >/dev/null
    i=0
    until atak_running; do
        i=$((i + 1))
        [ "$i" -le 20 ] || phone_stop "ATAK did not start within 20 seconds"
        $SLEEP 1
    done
    ok "ATAK is running"

    say "On the phone: if ATAK asks to use your location, Allow. Then wait until ATAK's location"
    say "box (bottom right) shows a position, not NO GNSS: indoors, a minute or two."
    say "8089 is not linked yet: nothing reaches TAK Server until you press Enter."
    ask "Press Enter here once the box shows a position (or type s and Enter to stop):"
    [ "$ans" != s ] || phone_stop "you stopped while waiting for ATAK's position: 8089 not linked, nothing reached TAK Server"
    atak_running || phone_stop "ATAK is not running: 8089 was not linked"
    [ "$(location_state)" = on ] || phone_stop "the phone's Location is now off: 8089 was not linked"
    mark=$(report_mark) || phone_stop "TAK Server's database could not be read: 'sh pet-mac.sh up' again"

    info "[PHONE] linking 8089: ATAK can now reach TAK Server"
    link 8089 || phone_stop "port 8089 could not be linked"
    [ "$(links)" = "5443 8089 8443" ] || phone_stop "the links are not the three: $(links)"
    ok "linked: 8443, 5443 and 8089"
    info "waiting for ATAK to connect to TAK Server (up to $PHONE_WAIT s; ATAK's connection indicator turns green)"
    t=0
    while :; do
        r=$(new_reports "$mark") || r=
        set -- $r
        if [ $# -eq 2 ]; then
            [ "$2" -eq 0 ] || no_fix "$2 of $1 new"
            [ "$1" -eq 0 ] || break
        fi
        if [ "$t" -ge "$PHONE_WAIT" ]; then
            "$ADB" -s "$DEV" reverse --remove tcp:8089 </dev/null >>"$ST/adb.log" 2>&1
            phone_stop "ATAK sent TAK Server no report within $PHONE_WAIT s: 8089 is unlinked; unplug the cable and plug it in again"
        fi
        $SLEEP 3
        t=$((t + 3))
    done
    ok "ATAK is connected to TAK Server: its first report after about $t s"
    $SLEEP 5
    set -- $(new_reports "$mark")
    [ $# -eq 2 ] || phone_stop "TAK Server's database could not be read"
    [ "$2" -eq 0 ] || no_fix "$2 of $1 new"
    ok "TAK Server's new reports from the phone: $1, each with a real position (no no-fix report at 0, 0)"
    warn "TAK Server on this Mac now holds your phone's real position: clear it afterwards with 'sh pet-mac.sh clear-reports' (the guide, section 9)"

    say "In ATAK: the menu > Lingua Link Ledger; tap Status at the top of its pane."
    ask "Does Status read \"Reachable: chain ID 31337 (Hardhat).\", with the key set? (y or n)"
    case $ans in
        y | yes) ok "Status: Reachable, chain ID 31337 (Hardhat), the key set" ;;
        *) bad "Status did not read Reachable (the guide, section 10, Status)"
           say "The phone stays linked and connected. Once Status reads Reachable, carry on; or run this again."
           finish ;;
    esac
    say "READY: the phone is linked and connected. If anything goes wrong on the phone, run"
    say "'sh pet-mac.sh phone' again: it starts the phone part over. The chain and its records are kept."
    finish
}

# From down, stop and end: the phone's links removed, if adb and an allowed
# phone are there; nothing otherwise.
phone_off() {
    [ -x "$ADB" ] || return 0
    adb_devices | while read -r s st; do
        [ "$st" = device ] || continue
        if "$ADB" -s "$s" reverse --remove-all </dev/null >>"$ST/adb.log" 2>&1; then
            info "the phone's links to this Mac removed (adb reverse)"
        fi
    done
}

# --- end: the run's record list saved first, then everything stopped

# The dashboard's record list, as text: record numbers, fingerprints, the
# chain, transactions; a record on the chain holds no position. Read inside
# the dashboard's own container (it has Python), from its own port.
records_list() {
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
print("PET demonstration: the dashboard's record list, saved by sh pet-mac.sh end")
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

end_cmd() {
    begin end
    use_path
    if colima_running && docker ps --format '{{.Names}}' 2>/dev/null | grep -qx "$DASHBOARD"; then
        mkdir -p "$KIT/records"
        f=$KIT/records/PET_Records_$(date +%Y-%m-%d_%H%M%S).txt
        if records_list > "$f.part" 2>"$ST/records.log"; then
            mv "$f.part" "$f"
            ok "the record list saved before anything stopped: records/$(basename "$f") ($(grep -c '^Record ' "$f") records; no positions)"
        else
            rm -f "$f.part"
            bad "the chain is running but its record list could not be saved (state/records.log): nothing was stopped"
            say "NOT SAFE TO CLOSE YET: 'sh pet-mac.sh status', then this again."
            finish
        fi
        n=$(positions_count) || n=
        case $n in
            "" | *[!0-9]*) info "TAK Server's reports could not be counted" ;;
            0) ok "TAK Server holds no report with a position" ;;
            *) warn "TAK Server holds $n reports with your phone's real position: to clear them, 'sh pet-mac.sh up', then 'sh pet-mac.sh clear-reports' (the guide, section 9)" ;;
        esac
    else
        info "the servers are not running: no record list to save"
    fi
    phone_off
    if colima_running; then
        down_groups
        left=$(docker ps -aq 2>/dev/null | grep -c .)
        if [ "$left" -eq 0 ]; then ok "no container left"; else bad "$left containers left: 'sh pet-mac.sh status'"; fi
        if colima stop >>"$ST/colima.log" 2>&1; then ok "Colima's VM stopped"; else bad "colima stop: see state/colima.log"; fi
    else
        info "Colima's VM is not running"
    fi
    [ -x "$ADB" ] && "$ADB" kill-server </dev/null >/dev/null 2>&1 && info "adb stopped"
    if [ "$fail" -eq 0 ]; then
        say "READY TO CLOSE: everything is stopped. The phone keeps every record it saved."
        say "Turn the phone's Location and Wi-Fi as you like them, and unplug it."
    else
        say "NOT SAFE TO CLOSE YET: see the FAIL lines above, then run 'sh pet-mac.sh end' again."
    fi
    finish
}

# --- clear-reports: TAK Server's stored reports (the phone's positions)
# deleted, TAK's certificates kept (deploy/scripts/reset.sh)

clear_reports() {
    begin clear-reports
    use_path
    if ! colima_running || ! stack_up; then
        bad "the servers are not running: 'sh pet-mac.sh up' first, then this again"
        finish
    fi
    n=$(positions_count) || n=?
    info "TAK Server holds $n reports with a position: deleting TAK's stored data (its certificates are kept)"
    if sh "$KIT/deploy/scripts/reset.sh" mac --yes >"$ST/clear-reports.log" 2>&1; then
        ok "TAK Server's reports deleted and TAK started again (state/clear-reports.log)"
    else
        bad "reset: $(grep -m1 'PET:' "$ST/clear-reports.log" || tail -n 1 "$ST/clear-reports.log")"
        finish
    fi
    n=$(positions_count) || n=?
    if [ "$n" = 0 ]; then ok "TAK Server now holds no report with a position"; else bad "TAK Server still holds $n reports"; fi
    info "the phone reconnects by itself while it is linked; its next reports are stored again"
    finish
}

usage="usage: sh pet-mac.sh check | start | build-tak | secrets | device | atak | plugin <SHA-256> | maps | package | key [show] | up | phone | end | clear-reports | down | status | stop"
case ${1:-} in
    check) check ;;
    start) start ;;
    build-tak) build_tak ;;
    secrets) secrets_cmd "${2:-}" ;;
    device) device_cmd ;;
    atak) atak_cmd "${2:-}" ;;
    plugin) plugin_cmd "${2:-}" ;;
    maps) maps_cmd ;;
    package) package_cmd ;;
    key) key_cmd "${2:-}" ;;
    up) up ;;
    phone) phone ;;
    end) end_cmd ;;
    clear-reports) clear_reports ;;
    down) down ;;
    status) status ;;
    stop) stop ;;
    *) echo "$usage" >&2; exit 2 ;;
esac
