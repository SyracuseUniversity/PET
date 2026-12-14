#!/bin/sh
# PET (D84; Handoff 2 Section 9, S4: "the kit's checks tried here against
# stand-in macOS output"): runs pet-mac.sh on this PC, inside Linux, in
# fake kits whose colima, limactl and docker only print or record, with
# stand-ins for macOS's sw_vers, sysctl, uname, df, id, pgrep, lsof, xattr,
# shasum and firewall tool, for the user's adb and a phone (D103, a; D111),
# and for TAK's database and the dashboard in Docker. The fake kit
# carries both chips' files (D103, b); uname -m picks. Each case checks
# what the report says and the exit status.
# Usage: sh deploy/mackit/test-pet-mac.sh
set -u
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
pass=0
fail=0
ok() { echo "PASS $*"; pass=$((pass + 1)); }
bad() { echo "FAIL $*"; fail=$((fail + 1)); }

# --- the stand-ins for macOS's tools
stub=$work/stub
mkdir -p "$stub"
mk() { printf '#!/bin/sh\n%s\n' "$2" > "$stub/$1"; chmod 755 "$stub/$1"; }
mk sw_vers 'case $1 in -productVersion) echo "$FAKE_MACOS" ;; -buildVersion) echo 25A001 ;; esac'
mk sysctl 'case "$2" in hw.memsize) echo $((FAKE_MEM_GIB * 1073741824)) ;; hw.ncpu) echo "$FAKE_CPUS" ;; hw.model) echo Mac16,12 ;; esac'
mk uname '[ "$1" = -m ] && { echo "${FAKE_ARCH:-arm64}"; exit 0; }; exec /bin/uname "$@"'
mk df 'echo "Filesystem 1024-blocks Used Available Capacity Mounted"; echo "/dev/disk3s5 999 1 $((FAKE_FREE_GIB * 1048576)) 1% /"'
mk id '[ "$1" = -Gn ] && { echo "staff everyone admin"; exit 0; }; exec /usr/bin/id "$@"'
mk pgrep '[ -n "${FAKE_DOCKER_DESKTOP:-}" ]'
# lsof: check's busy port by its exit status; up's forwards from FAKE_LSOF,
# a file of lsof's listening lines (NAME is the 9th field, as on macOS).
mk lsof 'for a in "$@"; do [ "$a" = "-iTCP:${FAKE_PORT_BUSY:-none}" ] && exit 0; done
[ -f "${FAKE_LSOF:-/nonexistent}" ] || exit 1
port=; for a in "$@"; do case $a in -iTCP:*) port=${a#-iTCP:} ;; esac; done
echo "COMMAND PID USER FD TYPE DEVICE SIZE/OFF NODE NAME"
if [ -n "$port" ]; then grep ":$port (LISTEN)" "$FAKE_LSOF"; else cat "$FAKE_LSOF"; fi'
mk ifconfig 'for a in 127.0.0.1 ${FAKE_IPS:-192.168.1.23}; do printf "\tinet %s netmask 0xffffff00\n" "$a"; done'
mk xattr 'case $1 in -p) [ -n "${FAKE_QUARANTINE:-}" ] && ! grep -qxF "$3" "$FAKE_XATTR_LOG" 2>/dev/null ;; -d) echo "$3" >> "$FAKE_XATTR_LOG" ;; esac'
mk shasum 'shift 2; exec sha256sum "$@"'
mk socketfilterfw 'case $1 in --getglobalstate) echo "Firewall is enabled. (State = 1)" ;; --getblockall) echo "Firewall has block all state set to ${FAKE_BLOCKALL:-disabled}." ;; esac'

# --- a template kit
tpl=$work/tpl/PET-mac-kit
mkdir -p "$tpl/files" "$tpl/images" "$tpl/tak-packages" "$tpl/deploy/scripts" "$work/b"
cp "$here/pet-mac.sh" "$tpl/"
cat > "$tpl/files/colima-Darwin-arm64" <<'EOF'
#!/bin/sh
case $1 in
version) [ -n "${FAKE_BROKEN_COLIMA:-}" ] && { echo "colima: Exec format error"; exit 126; }
    echo "colima version 0.10.3" ;;
status) [ -f "$COLIMA_HOME/running" ] ;;
start)
    shift
    v=$(limactl --version)
    echo "start [$v] $*" >> "$COLIMA_HOME/calls"
    if [ -n "${FAKE_FAIL_LIMA:-}" ] && echo "$v" | grep -q "$FAKE_FAIL_LIMA"; then exit 1; fi
    # The rule Lima would read at this start.
    cp "$LIMA_HOME/_config/override.yaml" "$COLIMA_HOME/rule-seen" 2>/dev/null
    mkdir -p "$COLIMA_HOME/default"; : > "$COLIMA_HOME/default/colima.yaml"; : > "$COLIMA_HOME/running" ;;
delete) shift; rm -f "$COLIMA_HOME/running"; echo "delete $*" >> "$COLIMA_HOME/calls" ;;
stop) rm -f "$COLIMA_HOME/running"; echo stop >> "$COLIMA_HOME/calls" ;;
esac
EOF
mkdir -p "$work/b/docker"
cat > "$work/b/docker/docker" <<'EOF'
#!/bin/sh
# A loaded image is a file named for its reference; a ledger image's holds
# its arm64 manifest digest (FAKE_LOADED_DIGEST: a different one).
mark() { echo "$DOCKER_CONFIG/loaded-$(echo "$1" | tr '/@:' '___')"; }
case $1 in
--version) echo "Docker version 29.9.0, build test" ;;
version) echo "client 29.9.0, Docker Engine 29.5.2" ;;
info) echo "[[driver-type io.containerd.snapshotter.v1]]" ;;
compose) echo "Docker Compose version v5.6.0" ;;
buildx) echo "github.com/docker/buildx v0.38.0" ;;
image)
    shift 2; ref=; plat=
    while [ $# -gt 0 ]; do case $1 in --platform) plat=$2; shift 2 ;; -f) shift 2 ;; *) ref=$1; shift ;; esac; done
    [ -f "$(mark "$ref")" ] || exit 1
    [ -z "$plat" ] || cat "$(mark "$ref")" ;;
load)
    f=$(basename "$3")
    while read -r n d file; do if [ "$file" = "$f" ]; then : > "$(mark "$n@$d")"; fi; done < "$PET_KIT_DIR/images/images.txt"
    grep -v '^#' "$PET_KIT_DIR/images/ledger-images.txt" | while read -r ref d file; do
        if [ "$file" = "$f" ]; then echo "${FAKE_LOADED_DIGEST:-$d}" > "$(mark "$ref")"; fi; done ;;
ps) [ -f "$COLIMA_HOME/containers" ] || exit 0
    case "$*" in
    *Names*) printf '%s\n' pet-tak-tak-db-1 pet-tak-takserver-1 pet-ledger-chain-1 pet-ledger-gateway-1 pet-ledger-dashboard-1 ;;
    *) echo 0123456789ab ;;
    esac ;;
# D111: TAK's database (phone's report counts) and the dashboard's records.
exec) case "$*" in
    *pet-tak-tak-db-1*psql*) sql=$(cat)
        case $sql in
        *"max(id)"*) echo "${FAKE_MARK:-100}" ;;
        *"where id >"*) echo "${FAKE_REPORTS:-2} ${FAKE_NOFIX:-0}" ;;
        *">= 1000"*) if [ -f "$COLIMA_HOME/cleared" ]; then echo 0; else echo "${FAKE_POSITIONS:-3}"; fi ;;
        esac ;;
    *pet-ledger-dashboard-1*python*) cat > /dev/null
        [ -z "${FAKE_RECORDS_FAIL:-}" ] || exit 1
        printf 'Records: 2\n\nRecord 1\n  SHA-256 fingerprint: aa\n\nRecord 2\n  SHA-256 fingerprint: bb\n' ;;
    *) exit 1 ;;
    esac ;;
esac
EOF
chmod 755 "$tpl/files/colima-Darwin-arm64" "$work/b/docker/docker"
tar -czf "$tpl/files/docker-29.9.0.tgz" -C "$work/b" docker/docker
for f in docker-compose-darwin-aarch64 buildx-v0.38.0.darwin-arm64; do printf '#!/bin/sh\necho plugin\n' > "$tpl/files/$f"; done
for v in 2.1.2 2.2.1 1.2.3; do
    mkdir -p "$work/l$v/bin" "$work/l$v/share/lima"
    printf '#!/bin/sh\necho "limactl version %s"\n' "$v" > "$work/l$v/bin/limactl"
    chmod 755 "$work/l$v/bin/limactl"
    tar -czf "$tpl/files/lima-$v-Darwin-arm64.tar.gz" -C "$work/l$v" bin share
done
echo "not a disk" > "$tpl/files/ubuntu-24.04-minimal-cloudimg-arm64-docker.raw.gz"
# D103, b: the Intel files beside them, each saying it is the Intel one.
sed 's/colima version 0.10.3/colima version 0.10.3 (x86_64)/' "$tpl/files/colima-Darwin-arm64" > "$tpl/files/colima-Darwin-x86_64"
mkdir -p "$work/bx/docker"
sed 's/build test"/build test-x86_64"/' "$work/b/docker/docker" > "$work/bx/docker/docker"
chmod 755 "$tpl/files/colima-Darwin-x86_64" "$work/bx/docker/docker"
tar -czf "$tpl/files/docker-29.9.0-x86_64.tgz" -C "$work/bx" docker/docker
for f in docker-compose-darwin-x86_64 buildx-v0.38.0.darwin-amd64; do printf '#!/bin/sh\necho plugin x86_64\n' > "$tpl/files/$f"; done
for v in 2.1.2 2.2.1 1.2.3; do
    mkdir -p "$work/lx$v/bin" "$work/lx$v/share/lima"
    printf '#!/bin/sh\necho "limactl version %s x86_64"\n' "$v" > "$work/lx$v/bin/limactl"
    chmod 755 "$work/lx$v/bin/limactl"
    tar -czf "$tpl/files/lima-$v-Darwin-x86_64.tar.gz" -C "$work/lx$v" bin share
done
echo "not a disk either" > "$tpl/files/ubuntu-24.04-minimal-cloudimg-amd64-docker.raw.gz"
echo "a" > "$tpl/images/eclipse-temurin.tar"
echo "b" > "$tpl/images/postgres.tar"
printf '%s\n' "eclipse-temurin sha256:51d3 eclipse-temurin.tar" "postgres sha256:8822 postgres.tar" > "$tpl/images/images.txt"
echo "c" > "$tpl/images/pet-chain-t1-arm64.tar"
echo "g" > "$tpl/images/pet-gateway-t1-arm64.tar"
echo "cx" > "$tpl/images/pet-chain-t1-amd64.tar"
echo "gx" > "$tpl/images/pet-gateway-t1-amd64.tar"
printf '%s\n' "# <tag> <its linux/<arch> manifest digest> <file> (D88, a; D103, b)" \
    "pet/chain:t1-arm64 sha256:c0de pet-chain-t1-arm64.tar" \
    "pet/gateway:t1-arm64 sha256:9a7e pet-gateway-t1-arm64.tar" \
    "pet/chain:t1-amd64 sha256:c0dx pet-chain-t1-amd64.tar" \
    "pet/gateway:t1-amd64 sha256:9a7x pet-gateway-t1-amd64.tar" > "$tpl/images/ledger-images.txt"
# adb (D103, a; D111), the user's own download in ~/Downloads/platform-tools:
# a stand-in phone. It records each call; FAKE_ADB_DEVICES is
# "<serial> <state>;..."; the phone's links are kept in ~/adb-reverse, its
# packages in ~/phone/pkg-<name> (each holding its versionName), its storage
# under ~/phone/fs (its /sdcard/ maps there), ATAK running while
# ~/phone/running exists. Any other shell command runs in that storage.
pin=$(sed -n 's/^ADB_PINNED=//p' "$here/pet-mac.sh")
mkdir -p "$work/Downloads/platform-tools"
cat > "$work/Downloads/platform-tools/adb" <<'EOF'
#!/bin/sh
echo "$*" >> "$HOME/adb-calls"
P=$HOME/phone
FS=$P/fs
mkdir -p "$FS/sdcard/Download"
case $1 in
version) [ -n "${FAKE_ADB_BROKEN:-}" ] && { echo "adb: bad CPU type in executable"; exit 126; }
    printf 'Android Debug Bridge version 1.0.41\nVersion %s-12345678\nInstalled as %s\n' "${FAKE_ADB_VERSION:-@PIN@}" "$0" ;;
devices) echo "List of devices attached"
    [ -z "${FAKE_ADB_DEVICES:-}" ] || echo "$FAKE_ADB_DEVICES" | tr ';' '\n' | tr ' ' '\t' ;;
kill-server) : ;;
-s) shift 2
    case $1 in
    shell) shift
        c="$*"
        set -- $c
        case $c in
        "getprop ro.product.model") echo SM-G996U ;;
        "getprop ro.build.version.release") echo "${FAKE_ANDROID:-15}" ;;
        "getprop ro.build.version.sdk") echo "${FAKE_SDK:-35}" ;;
        "pm list packages "*) [ ! -f "$P/pkg-$4" ] || echo "package:$4" ;;
        "dumpsys package "*) [ ! -f "$P/pkg-$3" ] || echo "    versionName=$(cat "$P/pkg-$3")" ;;
        "am force-stop "*) [ -n "${FAKE_ATAK_UNSTOPPABLE:-}" ] || rm -f "$P/running" ;;
        "am start "*) [ -n "${FAKE_ATAK_NO_START:-}" ] || : > "$P/running" ;;
        "pidof "*) [ ! -f "$P/running" ] || echo 4242 ;;
        "cmd location is-location-enabled") echo "${FAKE_LOCATION:-true}" ;;
        "settings get secure location_mode") echo 3 ;;
        "settings get secure location_providers_allowed") echo gps,network ;;
        "settings get global wifi_on") echo "${FAKE_WIFI:-1}" ;;
        "cmd wifi status") echo "Wifi is enabled" ;;
        "input text "*) [ -z "${FAKE_INPUT_FAIL:-}" ] || exit 1; echo "$3" > "$P/typed" ;;
        *) out=$(sh -c "$(echo "$c" | sed "s#/sdcard/#$FS/sdcard/#g")")
           rc=$?
           [ -z "$out" ] || printf '%s\n' "$out" | sed "s#$FS##g"
           exit $rc ;;
        esac ;;
    install) shift
        [ "$1" != -r ] || shift
        [ -z "${FAKE_INSTALL_FAIL:-}" ] || { echo "Failure [INSTALL_FAILED_INSUFFICIENT_STORAGE]"; exit 1; }
        case $(basename "$1") in
        atak.apk) echo "5.8.0.6 (bf63dbe)" > "$P/pkg-com.atakmap.app.civ" ;;
        ATAK-Plugin-*) echo "1.0 (bebad572) - [5.8.0]" > "$P/pkg-com.atakmap.android.lingualinkledger.plugin" ;;
        esac
        echo "Performing Streamed Install"
        echo Success ;;
    push) mkdir -p "$FS$(dirname "$3")"
        cp "$2" "$FS$3"
        # ATAK's import, as the user would make it while the kit waits: its
        # unpacked copy (the .p12 and the .pref with both passwords) and its
        # own working copy of the .pref, stripped (Corrections 3.40).
        case $3 in */PET-mac-*.zip) if [ -n "${FAKE_IMPORT:-}" ]; then
            d=$FS/sdcard/atak/tools/datapackage/files/0b1c2d3e/certs
            mkdir -p "$d" "$FS/sdcard/atak/config/prefs"
            echo p12 > "$d/pet-device.p12"
            echo '<entry key="clientPassword0">x</entry>' > "$d/pet-mac.pref"
            echo '<entry key="description0">PET mac</entry>' > "$FS/sdcard/atak/config/prefs/pet-mac.pref"
            fi ;; esac
        echo "1 file pushed" ;;
    exec-out) [ "$2" != cat ] || cat "$FS$3" 2>/dev/null ;;
    reverse) case $2 in
        --list) cat "$HOME/adb-reverse" 2>/dev/null ;;
        --remove-all) rm -f "$HOME/adb-reverse" ;;
        --remove) grep -v " $3 " "$HOME/adb-reverse" > "$HOME/adb-reverse.n" 2>/dev/null
            mv "$HOME/adb-reverse.n" "$HOME/adb-reverse" ;;
        *) [ "$2" != "tcp:${FAKE_ADB_REFUSE:-none}" ] || { echo "adb: error: closed"; exit 1; }
            # ATAK listens on the phone's 8443 while it runs (3.52).
            [ "$2" != tcp:8443 ] || [ ! -f "$P/running" ] || { echo "adb: error: cannot bind listener: Address already in use"; exit 1; }
            echo "UsbFfs $2 $3" >> "$HOME/adb-reverse"
            echo "${2#tcp:}" ;;
        esac ;;
    esac ;;
esac
EOF
sed -i "s/@PIN@/$pin/" "$work/Downloads/platform-tools/adb"
chmod 755 "$work/Downloads/platform-tools/adb"
echo pkg > "$tpl/tak-packages/x.deb"
# The repo's lib.sh, host-addr.sh and mac.env, as the kit carries them; the
# group scripts stand in, recording each call and the secrets folder.
mkdir -p "$tpl/deploy/hosts"
cp "$here/../scripts/lib.sh" "$here/../scripts/host-addr.sh" "$tpl/deploy/scripts/"
cp "$here/../hosts/mac.env" "$tpl/deploy/hosts/"
# D119: stand-ins for the package's four tak.gov files; the template kit's
# mac.env names their SHA-256s (the real files cannot be matched here).
takf=$work/takfiles
mkdir -p "$takf"
for k in CORE_DEB DB_DEB GPG_KEY DEB_POLICY; do
    name=$(sed -n "s/^PET_TAK_$k=//p" "$tpl/deploy/hosts/mac.env")
    echo "stand-in for $name" > "$takf/$name"
    sed -i "s/^PET_TAK_${k}_SHA256=.*/PET_TAK_${k}_SHA256=$(sha256sum "$takf/$name" | cut -d' ' -f1)/" "$tpl/deploy/hosts/mac.env"
done
mkscript() { printf '#!/bin/sh\necho "%s $* [$PET_SECRETS_DIR] [${PET_FOR_BUILD:-}]" >> "$COLIMA_HOME/calls"\n%s\n' "$1" "$2" > "$tpl/deploy/scripts/$1"; }
mkscript up.sh '[ "$2" = --build-only ] || : > "$COLIMA_HOME/containers"; echo "$PET_TAK_DIR" > "$COLIMA_HOME/tak-dir"'
mkscript ledger.sh 'case $2 in check) echo "PET ledger check: 11 passed, 0 failed" ;; down) rm -f "$COLIMA_HOME/containers" ;; esac'
mkscript check.sh 'echo "PET check: 15 passed, 0 failed"'
mkscript down.sh 'rm -f "$COLIMA_HOME/containers"'
mkscript reset.sh ': > "$COLIMA_HOME/cleared"'
sums() { (cd "$1" && find . -type f ! -path ./SHA256SUMS ! -path './state/*' | sed 's#^\./##' | LC_ALL=C sort | while read -r f; do sha256sum "$f"; done > SHA256SUMS); }
sums "$tpl"

# --- one case: a fresh copy of the kit, pet-mac.sh run with the stand-ins
n=0
kit=
out=
rc=0
run() { # command, its arguments, then VAR=value ...; INPUT: the keyboard
    cmd=$1
    shift
    args=
    while [ $# -gt 0 ]; do case $1 in *=*) break ;; *) args="$args $1"; shift ;; esac; done
    if [ "${KEEP:-}" != 1 ]; then
        n=$((n + 1))
        kit=$work/case$n/${KITNAME:-PET-mac-kit}
        mkdir -p "$(dirname "$kit")"
        cp -r "$tpl" "$kit"
    fi
    # PET_TEST_SH: the shell pet-mac.sh runs in (macOS's /bin/sh is bash in
    # POSIX mode: PET_TEST_SH="bash --posix")
    out=$(printf "${INPUT:-}" | env PET_KIT_TEST_PATH="$stub" PET_FIREWALL_TOOL="$stub/socketfilterfw" \
        FAKE_XATTR_LOG="$work/xattr$n.log" HOME="$work" PET_TEST_SLEEP=true "$@" ${PET_TEST_SH:-sh} "$kit/pet-mac.sh" "$cmd" $args 2>&1)
    rc=$?
}
has() { # label, text expected in the report
    if echo "$out" | grep -qF -- "$2"; then ok "$1: $2"; else bad "$1: no \"$2\" in:"; echo "$out" | sed 's/^/      /'; fi
}
status() { if [ "$rc" = "$2" ]; then ok "$1: exit $2"; else bad "$1: exit $rc, want $2"; fi; }
M26="FAKE_MACOS=26.1 FAKE_MEM_GIB=32 FAKE_CPUS=10 FAKE_FREE_GIB=200"

run check $M26 FAKE_QUARANTINE=1
has "macOS 26, 32 GiB" "PASS macOS 26.1: Lima 2.1.2, with 2.2.1 if Colima will not start"
has "macOS 26, 32 GiB" "PASS Colima's VM: 10 GiB of memory"
has "macOS 26, 32 GiB" "PASS Colima's VM: 6 processors"
has "macOS 26, 32 GiB" "PASS Colima's VM: a 60 GiB disk"
has "macOS 26, 32 GiB" "PASS limactl: limactl version 2.1.2"
has "macOS 26, 32 GiB" "PASS every kit file matches SHA256SUMS (34 files)"
has "macOS 26, 32 GiB" "PASS macOS's download quarantine cleared from 35 of the kit's own files"
has "macOS 26, 32 GiB" "PASS colima version: colima version 0.10.3"
has "macOS 26, 32 GiB" "INFO firewall: Firewall is enabled. (State = 1)"
has "macOS 26, 32 GiB" "INFO this user is an administrator (the kit needs no administrator rights)"
has "macOS 26, 32 GiB" "PASS ports 8089 8443 5443 are free"
has "macOS 26, 32 GiB" "kit at ~/case1/PET-mac-kit"
status "macOS 26, 32 GiB" 0
if [ -x "$kit/state/bin/colima" ] && [ -x "$kit/state/docker/cli-plugins/docker-compose" ] &&
        [ -x "$kit/state/lima-2.1.2/bin/limactl" ] && [ ! -e "$kit/state/lima-1.2.3" ]; then
    ok "macOS 26: the tools and Lima 2.1.2 only, unpacked inside the kit"
else bad "macOS 26: the unpacked tools"; fi
has "macOS 26, 32 GiB" "PASS Apple silicon (arm64): the kit's arm64 files"
if cmp -s "$kit/state/bin/colima" "$kit/files/colima-Darwin-arm64" &&
        cmp -s "$kit/state/docker/cli-plugins/docker-compose" "$kit/files/docker-compose-darwin-aarch64" &&
        ! grep -q x86_64 "$kit/state/lima-2.1.2/bin/limactl" "$kit/state/bin/docker"; then
    ok "Apple silicon: the arm64 colima, docker, compose and Lima unpacked, no Intel file"
else bad "Apple silicon: an Intel file was unpacked"; fi

KEEP=1 run start FAKE_FAIL_LIMA=2.1.2
has "start, 2.1.2 fails" "WARN Colima did not start with Lima 2.1.2: trying 2.2.1 (D84, 2)"
has "start, 2.1.2 fails" "PASS Colima's VM is running (Lima 2.2.1)"
has "start, 2.1.2 fails" "PASS Docker keeps images in containerd"
has "start, 2.1.2 fails" "PASS base image loaded from images/eclipse-temurin.tar, at its pinned digest"
has "start, 2.1.2 fails" "PASS base image loaded from images/postgres.tar, at its pinned digest"
has "start, 2.1.2 fails" "PASS ledger image pet/chain:t1-arm64 loaded from images/pet-chain-t1-arm64.tar, its arm64 manifest sha256:c0de... as recorded"
has "start, 2.1.2 fails" "PASS ledger image pet/gateway:t1-arm64 loaded from images/pet-gateway-t1-arm64.tar, its arm64 manifest sha256:9a7e... as recorded"
status "start, 2.1.2 fails" 0
if [ ! -e "$kit/state/docker/loaded-pet_chain_t1-amd64" ] && [ ! -e "$kit/state/docker/loaded-pet_gateway_t1-amd64" ]; then
    ok "start, Apple silicon: no amd64 ledger image loaded"
else bad "start, Apple silicon: an amd64 ledger image was loaded"; fi
if grep -q 'guestIPMustBeZero: true' "$kit/state/colima/rule-seen" && grep -q 'ignore: true' "$kit/state/colima/rule-seen" &&
        ! grep -q hostIP "$kit/state/colima/rule-seen"; then
    ok "start: the VM started with the kit's rule, nothing on 0.0.0.0 forwarded, no address"
else bad "start: the rule Lima read: $(cat "$kit/state/colima/rule-seen" 2>&1)"; fi
c=$(cat "$kit/state/colima/calls")
case $c in *"start [limactl version 2.1.2] --vm-type vz --arch aarch64 --runtime docker --cpu 6 --memory 10 --disk 60 --disk-image $kit/files/ubuntu-24.04-minimal-cloudimg-arm64-docker.raw.gz --mount $kit --ssh-config=false"*"delete --force"*"start [limactl version 2.2.1]"*)
    ok "start: Colima's flags (vz, the kit's disk image, its sizes, only the kit mounted, no ~/.ssh/config), then delete, then 2.2.1" ;;
*) bad "start: Colima's calls were: $c" ;; esac
KEEP=1 run start
has "start again" "INFO the kit's VM is already running"
has "start again" "already loaded"
has "start again" "PASS ledger image pet/gateway:t1-arm64 already loaded, its arm64 manifest sha256:9a7e... as recorded"
status "start again" 0

# --- up and down, the meeting (D87; D88, b; D89), in the same kit:
# ~/pet-secrets as the USB would leave it, with its manifest, and Lima's
# listeners as lsof would show them.
A=192.168.8.20
sec=$work/pet-secrets
calls=$kit/state/colima/calls
rule=$kit/state/lima/_config/override.yaml
manifest() { sums "$sec"; }
mksecrets() { # address
    rm -rf "$sec"
    # As make_mac_usb.py --no-package leaves it (D105, 3): no package.
    mkdir -p "$sec/hosts" "$sec/ca" "$sec/tls/mac" "$sec/tak/mac/files" "$sec/tak/mac/phones"
    printf 'PET_BIND_ADDR=%s\nPET_CERT_IPS=%s\n' "$1" "$1" > "$sec/hosts/mac.env"
    printf '%s\n' PET_TAK_DB_PASSWORD=d0123456789abcdef PET_TAK_DB_ADMIN_PASSWORD=a0123456789abcdef \
        PET_GATEWAY_PHONE_KEYS=phone1:k0123456789abcdef > "$sec/secrets.env"
    for f in ca/ca.pem tls/mac/server.pem tls/mac/server.key tak/mac/files/ca.pem "tak/mac/files/$1.jks" \
            tak/mac/phones/phone1.pem; do echo x > "$sec/$f"; done
    manifest
}
lsof_ok=$work/lsof-ok
for l in "5u $A:8089" "6u $A:8443" "7u $A:5443" "8u 127.0.0.1:8545"; do
    echo "ssh 4242 user ${l% *} IPv4 0x1 0t0 TCP ${l#* } (LISTEN)"
done > "$lsof_ok"
lsof_any=$work/lsof-any
{ cat "$lsof_ok"; echo "ssh 4242 user 9u IPv4 0x1 0t0 TCP *:8089 (LISTEN)"; } > "$lsof_any"
UP="FAKE_IPS=$A PET_FWD_WAIT=0 FAKE_LSOF=$lsof_ok"
n0=$(wc -l < "$calls")

rm -rf "$sec"
KEEP=1 run up $UP
has "up, no secrets" "FAIL no ~/pet-secrets/SHA256SUMS: 'sh pet-mac.sh secrets' copies the key set into it (the guide, section 4)"
status "up, no secrets" 1
mksecrets $A
echo changed >> "$sec/tls/mac/server.pem"
KEEP=1 run up $UP
has "up, a file changed since the manifest" "FAIL ~/pet-secrets differs from its manifest: tls/mac/server.pem: FAILED"
status "up, a file changed since the manifest" 1
mksecrets $A
echo x > "$sec/ca/extra.pem"
KEEP=1 run up $UP
has "up, a file the manifest does not list" "FAIL ~/pet-secrets holds files its manifest does not list: ca/extra.pem"
status "up, a file the manifest does not list" 1
mksecrets $A
rm "$sec/hosts/mac.env"
manifest
KEEP=1 run up $UP
has "up, no address" "FAIL no ~/pet-secrets/hosts/mac.env: 'sh pet-mac.sh secrets' again (the key set holds it)"
status "up, no address" 1
mksecrets $A
echo "PET_SECRETS_DIR=/tmp" >> "$sec/hosts/mac.env"
manifest
KEEP=1 run up $UP
has "up, another name in hosts/mac.env" "may set only PET_BIND_ADDR, PET_CERT_IPS, PET_CERT_DNS and PET_CHAIN: PET_SECRETS_DIR=/tmp"
status "up, another name in hosts/mac.env" 1
mksecrets 0.0.0.0
KEEP=1 run up $UP
has "up, a wildcard" "PET_BIND_ADDR is empty or a wildcard"
status "up, a wildcard" 1
mksecrets $A
KEEP=1 run up FAKE_IPS=10.0.0.5 PET_FWD_WAIT=0 FAKE_LSOF="$lsof_ok"
has "up, not this Mac's address" "FAIL $A is not one of this Mac's addresses (127.0.0.1 10.0.0.5): is the Mac on the demo network?"
status "up, not this Mac's address" 1
rm "$sec/tls/mac/server.key"
manifest
KEEP=1 run up $UP
has "up, a secret missing" "FAIL not in ~/pet-secrets (the key set holds them: 'sh pet-mac.sh secrets'): tls/mac/server.key"
status "up, a secret missing" 1
mksecrets $A
grep -v '^PET_TAK_DB_ADMIN_PASSWORD=' "$sec/secrets.env" > "$work/s" && mv "$work/s" "$sec/secrets.env"
manifest
KEEP=1 run up $UP
has "up, a database password missing" "FAIL not in ~/pet-secrets (the key set holds them: 'sh pet-mac.sh secrets'): PET_TAK_DB_ADMIN_PASSWORD(secrets.env)"
status "up, a database password missing" 1
mksecrets $A
echo k > "$sec/ca/ca.key"
manifest
KEEP=1 run up $UP
has "up, the CA's key" "FAIL the demo CA's key or its passphrase is in ~/pet-secrets"
status "up, the CA's key" 1
mksecrets $A
echo x > "$sec/tls/._server.pem"
chmod 555 "$sec/tls"
KEEP=1 run up $UP
chmod 755 "$sec/tls"
has "up, a Finder file that cannot be removed" "FAIL ~/pet-secrets: 1 of Finder's .DS_Store or ._ files could not be removed"
status "up, a Finder file that cannot be removed" 1
if [ "$(wc -l < "$calls")" = "$n0" ] && ! grep -q hostIP "$rule"; then
    ok "up's twelve refusals: nothing started or restarted, and the rule names no address"
else bad "up's refusals: $(tail -n +$((n0 + 1)) "$calls" | tr '\n' ';') $(grep hostIP "$rule")"; fi

mksecrets $A
# D105, 2: Finder's own files, written where Finder opened a folder, are
# removed before the check, so none reaches TAK's volume or is read as a
# phone's certificate (._phone1.pem would match phones/*.pem).
echo x > "$sec/.DS_Store"
echo x > "$sec/tls/._server.pem"
echo x > "$sec/tak/mac/phones/._phone1.pem"
echo x > "$sec/tak/mac/files/.DS_Store"
KEEP=1 run up $UP
has "up" "INFO removed 4 of Finder's own files (.DS_Store, ._*) from ~/pet-secrets, before its check (D105, 2)"
if [ -z "$(find "$sec" \( -name .DS_Store -o -name '._*' \))" ] && [ -f "$sec/tak/mac/phones/phone1.pem" ] &&
        [ -f "$sec/tls/mac/server.pem" ]; then
    ok "up: Finder's four files gone from ~/pet-secrets, every listed file still there"
else bad "up: Finder's files left: $(find "$sec" \( -name .DS_Store -o -name '._*' \) | tr '\n' ' ')"; fi
has "up" "PASS ~/pet-secrets matches its manifest, 8 files, and holds nothing else (D89)"
has "up" "PASS $A is one of this Mac's addresses (D87, 1)"
has "up" "PASS the secrets are in ~/pet-secrets"
has "up" "INFO restarting Colima's VM, so Lima reads the rule for $A and mounts ~/pet-secrets"
has "up" "PASS Colima's VM started with the rule for $A and ~/pet-secrets mounted read-only"
has "up" "PASS the ledger images are loaded, each at its recorded manifest"
has "up" "PASS TAK Server is up (state/up-tak.log)"
has "up" "PASS the chain and the gateway are up (state/up-ledger.log)"
for p in 8089 8443 5443; do has "up" "PASS port $p: forwarded to $A:$p only"; done
has "up" "PASS nothing of the VM's listens on every interface of this Mac"
has "up" "PASS TAK's check: 15 passed, 0 failed"
has "up" "PASS the ledger check: 11 passed, 0 failed"
status "up" 0
{
    echo "# PET's Mac kit (D87, 1): written by pet-mac.sh, read by Lima at each start."
    echo "portForwards:"
    for p in 8089 8443 5443; do
        printf -- '- guestIP: "127.0.0.1"\n  guestPort: %s\n  hostIP: "%s"\n  hostPort: %s\n  proto: tcp\n' $p $A $p
    done
    printf -- '- guestIP: "0.0.0.0"\n  guestIPMustBeZero: true\n  guestPortRange: [1, 65535]\n  proto: any\n  ignore: true\n'
} > "$work/rule-want"
if cmp -s "$kit/state/colima/rule-seen" "$work/rule-want"; then
    ok "up: the VM restarted with the rule: 8089, 8443 and 5443 to $A only, nothing on 0.0.0.0"
else bad "up: the rule Lima read:"; cat "$kit/state/colima/rule-seen"; fi
c=$(tail -n +$((n0 + 1)) "$calls" | tr '\n' ';')
case $c in "stop;start [limactl version 2.2.1] "*" --mount $kit --mount $sec --ssh-config=false;up.sh mac [$sec] [];ledger.sh mac up [$sec] [];check.sh mac [$sec] [];ledger.sh mac check [$sec] [];")
    ok "up: stop, start with ~/pet-secrets mounted read-only, then up.sh, ledger.sh up and both checks, from ~/pet-secrets" ;;
*) bad "up: the calls were: $c" ;; esac
n1=$(wc -l < "$calls")
KEEP=1 run up $UP
has "up again" "PASS Colima's VM is running with the rule for $A and ~/pet-secrets mounted read-only"
status "up again" 0
if ! tail -n +$((n1 + 1)) "$calls" | grep -qE '^(stop|start)'; then ok "up again: no restart"; else bad "up again: the VM restarted"; fi
KEEP=1 run up FAKE_IPS=$A PET_FWD_WAIT=0 FAKE_LSOF="$lsof_any"
has "up, a port on every interface" "FAIL port 8089: listening on *:8089 $A:8089, not on $A:8089 only"
has "up, a port on every interface" "FAIL the VM's ports on every interface of this Mac: *:8089"
status "up, a port on every interface" 1

n1=$(wc -l < "$calls")
KEEP=1 run down
has "down" "PASS TAK and the ledger group stopped; their volumes kept (state/down.log)"
has "down" "INFO the kit's Lima rule names no address: from the VM's next start nothing reaches the demo network"
status "down" 0
c=$(tail -n +$((n1 + 1)) "$calls" | tr '\n' ';')
if [ "$c" = "down.sh mac [$sec] [1];ledger.sh mac down [$sec] [1];" ] && ! grep -q hostIP "$rule"; then
    ok "down: both groups stopped without the address (PET_FOR_BUILD); the rule names no address"
else bad "down: calls $c; rule: $(grep hostIP "$rule")"; fi
KEEP=1 run up $UP
n1=$(wc -l < "$calls")
KEEP=1 run stop
has "stop after up" "PASS TAK and the ledger group stopped; their volumes kept"
has "stop after up" "PASS Colima's VM stopped"
status "stop after up" 0
c=$(tail -n +$((n1 + 1)) "$calls" | tr '\n' ';')
if [ "$c" = "down.sh mac [$sec] [1];ledger.sh mac down [$sec] [1];stop;" ]; then ok "stop: the groups first, then the VM"; else bad "stop: calls $c"; fi

# --- the phone on a USB cable (D103, a): 127.0.0.1 and adb reverse, in
# the same kit; the servers' listeners on the Mac's 127.0.0.1.
lsof_lo=$work/lsof-lo
for l in "5u 127.0.0.1:8089" "6u 127.0.0.1:8443" "7u 127.0.0.1:5443" "8u 127.0.0.1:5480"; do
    echo "ssh 4242 user ${l% *} IPv4 0x1 0t0 TCP ${l#* } (LISTEN)"
done > "$lsof_lo"
mksecrets 127.0.0.2
KEEP=1 run up PET_FWD_WAIT=0 FAKE_LSOF="$lsof_lo"
has "up, 127.0.0.2" "FAIL PET_BIND_ADDR 127.0.0.2 is not 127.0.0.1 (the phone by USB) nor an IPv4 address on the demo network"
status "up, 127.0.0.2" 1
mksecrets 127.0.0.1
KEEP=1 run up PET_FWD_WAIT=0 FAKE_LSOF="$lsof_lo"
has "up, 127.0.0.1" "PASS 127.0.0.1: the phone on a USB cable, through adb reverse ('sh pet-mac.sh phone'); nothing listens on any network (D103, a)"
has "up, 127.0.0.1" "PASS the secrets are in ~/pet-secrets: the certificate for 127.0.0.1 and its key"
for p in 8089 8443 5443; do has "up, 127.0.0.1" "PASS port $p: forwarded to 127.0.0.1:$p only"; done
has "up, 127.0.0.1" "PASS nothing of the VM's listens on every interface of this Mac"
has "up, 127.0.0.1" "INFO the dashboard, in this Mac's own browser: http://127.0.0.1:5480/dashboard (D102, 1)"
has "up, 127.0.0.1" "INFO the phone: its cable in, then 'sh pet-mac.sh phone' (D103, a)"
status "up, 127.0.0.1" 0
if [ "$(grep -c 'hostIP: "127.0.0.1"' "$kit/state/colima/rule-seen")" = 3 ] && grep -q 'ignore: true' "$kit/state/colima/rule-seen"; then
    ok "up, 127.0.0.1: the VM's rule forwards the three ports to the Mac's 127.0.0.1 only, nothing on 0.0.0.0"
else bad "up, 127.0.0.1: the rule Lima read:"; cat "$kit/state/colima/rule-seen"; fi
# D111: a new ~/pet-secrets (sh pet-mac.sh secrets) restarts the VM at up.
n1=$(wc -l < "$calls")
echo "PET_TAK_DB_PASSWORD=d9999999999999999" > "$work/s"; grep -v '^PET_TAK_DB_PASSWORD=' "$sec/secrets.env" >> "$work/s"
mv "$work/s" "$sec/secrets.env"; manifest
KEEP=1 run up PET_FWD_WAIT=0 FAKE_LSOF="$lsof_lo"
status "up, a new key set" 0
if tail -n +$((n1 + 1)) "$calls" | grep -q '^stop$'; then ok "up, a new key set: the VM restarted, so it mounts the new ~/pet-secrets"; else
    bad "up, a new key set: no restart"; fi

# The phone's state: ATAK and the plugin as the user installed them.
P=$work/phone
phone_reset() { rm -rf "$P" "$work/adb-reverse" "$work/adb-calls"; mkdir -p "$P"
    echo "5.8.0.6 (bf63dbe)" > "$P/pkg-com.atakmap.app.civ"
    echo "1.0 (bebad572) - [5.8.0]" > "$P/pkg-com.atakmap.android.lingualinkledger.plugin"; }
last_report() { ls "$kit"/state/report-"$1"-* | tail -n 1; }
phone_reset
KEEP=1 run phone PET_ADB="$work/none"
has "phone, no adb" "FAIL no adb at ~/none: unpack Google's Platform-Tools $pin in ~/Downloads (the guide)"
has "phone, no adb" "STOPPED: fix the cause, then run 'sh pet-mac.sh phone' again"
status "phone, no adb" 1
KEEP=1 run phone FAKE_ADB_BROKEN=1
has "phone, adb will not run" "FAIL adb will not run: adb: bad CPU type in executable"
status "phone, adb will not run" 1
KEEP=1 run phone
has "phone, none attached" "FAIL no phone: plug it in with its cable, unlock it, and check that USB debugging is on"
status "phone, none attached" 1
KEEP=1 run phone FAKE_ADB_DEVICES="R5CT0001 device;emulator-5554 device"
has "phone, two devices" "FAIL 2 Android devices are attached: unplug all but the phone (and close any emulator)"
status "phone, two devices" 1
KEEP=1 run phone FAKE_ADB_DEVICES="R5CT0001 unauthorized"
has "phone, not allowed yet" "FAIL the phone has not allowed this Mac yet: unlock it, tap Allow on \"Allow USB debugging?\""
status "phone, not allowed yet" 1
KEEP=1 run phone FAKE_ADB_DEVICES="R5CT0001 offline"
has "phone, offline" "FAIL the phone is offline to adb: unplug it, plug it in again, unlock it, then run this again"
status "phone, offline" 1
KEEP=1 run phone FAKE_ADB_DEVICES="R5CT0001 device" FAKE_LOCATION=false
has "phone, Location off" "FAIL the phone's Location is off: turn it on"
status "phone, Location off" 1
KEEP=1 run phone FAKE_ADB_DEVICES="R5CT0001 device" FAKE_WIFI=0
has "phone, Wi-Fi off" "FAIL the phone's Wi-Fi is off: turn it on"
status "phone, Wi-Fi off" 1
rm "$P/pkg-com.atakmap.android.lingualinkledger.plugin"
KEEP=1 run phone FAKE_ADB_DEVICES="R5CT0001 device"
has "phone, no plugin" "FAIL the plugin is not on the phone: 'sh pet-mac.sh plugin <its SHA-256>' first"
status "phone, no plugin" 1
[ ! -e "$work/adb-reverse" ] && ok "phone's nine refusals: nothing linked" || bad "phone's refusals: $(cat "$work/adb-reverse")"

phone_reset
: > "$P/running"
echo "UsbFfs tcp:9999 tcp:9999" > "$work/adb-reverse"
KEEP=1 INPUT='\ny\n' run phone FAKE_ADB_DEVICES="R5CT0001 device"
has "phone" "PASS adb: Platform-Tools $pin, the version the guide pins"
has "phone" "PASS one phone attached and allowed: SM-G996U, Android 15"
has "phone" "PASS TAK Server, the chain and the gateway are running ('sh pet-mac.sh up')"
has "phone" "PASS the plugin: 1.0 (bebad572) - [5.8.0], the build this package carries"
has "phone" "PASS the phone's Location and Wi-Fi are on (read only: the kit changes no phone setting)"
has "phone" "INFO [PHONE] force stopping ATAK"
has "phone" "PASS linked: 8443 and 5443"
has "phone" "PASS ATAK is running"
has "phone" "ASK  Press Enter here once the box shows a position"
has "phone" "PASS linked: 8443, 5443 and 8089"
has "phone" "PASS ATAK is connected to TAK Server"
has "phone" "PASS TAK Server's new reports from the phone: 2, each with a real position (no no-fix report at 0, 0)"
has "phone" "WARN TAK Server on this Mac now holds your phone's real position"
has "phone" "PASS Status: Reachable, chain ID 31337 (Hardhat), the key set"
has "phone" "READY: the phone is linked and connected."
status "phone" 0
o=$(grep -n -e 'reverse --remove-all' -e 'am force-stop' -e 'reverse tcp:8443' -e 'reverse tcp:5443' -e 'am start' -e 'reverse tcp:8089' \
    "$work/adb-calls" | sed 's/^\([0-9]*\):.* \(--remove-all\|force-stop\|tcp:8443\|tcp:5443\|start\|tcp:8089\).*/\2/' | tr '\n' ' ')
if [ "$o" = "--remove-all force-stop tcp:8443 tcp:5443 start tcp:8089 " ] && ! grep -q R5CT0001 "$(last_report phone)"; then
    ok "phone: the order that works (old links off, ATAK stopped, 8443, 5443, ATAK opened, then 8089); the serial not in the report"
else bad "phone: the order was: $o"; fi
[ "$(sed 's/^UsbFfs //' "$work/adb-reverse" | sort | tr '\n' ';')" = "tcp:5443 tcp:5443;tcp:8089 tcp:8089;tcp:8443 tcp:8443;" ] &&
    ok "phone: the three links, the old one gone" || bad "phone: links $(cat "$work/adb-reverse")"
phone_reset
KEEP=1 INPUT='\ny\n' run phone FAKE_ADB_DEVICES="R5CT0001 device" FAKE_NOFIX=1
has "phone, a no-fix report" "FAIL ATAK sent TAK Server a no-fix report (1 of 2 new): it had no position yet. 8089 is unlinked."
status "phone, a no-fix report" 1
! grep -q tcp:8089 "$work/adb-reverse" && ok "phone, a no-fix report: 8089 unlinked, 8443 and 5443 kept" || bad "phone, no-fix: $(cat "$work/adb-reverse")"
phone_reset
KEEP=1 INPUT='s\n' run phone FAKE_ADB_DEVICES="R5CT0001 device"
has "phone, stopped at the position" "FAIL you stopped while waiting for ATAK's position: 8089 not linked, nothing reached TAK Server"
status "phone, stopped at the position" 1
! grep -q tcp:8089 "$work/adb-reverse" && ok "phone, stopped: 8089 never linked" || bad "phone, stopped: $(cat "$work/adb-reverse")"
phone_reset
KEEP=1 run phone FAKE_ADB_DEVICES="R5CT0001 device"
has "phone, no one at the keyboard" "FAIL you stopped while waiting for ATAK's position"
status "phone, no one at the keyboard" 1
phone_reset
KEEP=1 INPUT='\ny\n' run phone FAKE_ADB_DEVICES="R5CT0001 device" FAKE_REPORTS=0 PET_PHONE_WAIT=6
has "phone, no report" "FAIL ATAK sent TAK Server no report within 6 s: 8089 is unlinked"
status "phone, no report" 1
phone_reset
KEEP=1 INPUT='\nn\n' run phone FAKE_ADB_DEVICES="R5CT0001 device"
has "phone, Status not reachable" "FAIL Status did not read Reachable (the guide, section 10, Status)"
status "phone, Status not reachable" 1
phone_reset
: > "$P/running"
KEEP=1 run phone FAKE_ADB_DEVICES="R5CT0001 device" FAKE_ATAK_UNSTOPPABLE=1
has "phone, ATAK will not stop" "FAIL ATAK did not stop: on the phone, Settings > Apps > ATAK > Force stop"
status "phone, ATAK will not stop" 1
phone_reset
KEEP=1 INPUT='\ny\n' run phone FAKE_ADB_DEVICES="R5CT0001 device" FAKE_ADB_VERSION=35.0.2
has "phone, another adb" "WARN adb: Platform-Tools 35.0.2, not $pin as the guide pins (it may still work)"
status "phone, another adb" 0
phone_reset
KEEP=1 INPUT='\ny\n' run phone FAKE_ADB_DEVICES="R5CT0001 device" FAKE_ADB_REFUSE=5443
has "phone, a port refused" "FAIL port 5443 could not be linked: unplug the cable and plug it in again"
status "phone, a port refused" 1
KEEP=1 run down FAKE_ADB_DEVICES="R5CT0001 device"
has "down, the phone attached" "INFO the phone's links to this Mac removed (adb reverse)"
status "down, the phone attached" 0
[ ! -e "$work/adb-reverse" ] && ok "down: the phone's links removed" || bad "down: still linked: $(cat "$work/adb-reverse")"

# --- D111: the package's steps, from a package folder as the zip unpacks
pkg=$work/Downloads/Mac+Android_Bluestack
mkpkg() {
    rm -rf "$pkg"
    mkdir -p "$pkg/PET-maps" "$pkg/key-set-1/pet-device"
    cp -r "$sec" "$pkg/key-set-1/pet-secrets"
    echo plugin-apk > "$pkg/ATAK-Plugin-lingualinkledger-1.0-bebad572-5.8.0-civ-debug.apk"
    echo '<customMapSource><name>USGS Imagery</name></customMapSource>' > "$pkg/PET-maps/USGS-Imagery.xml"
    echo '<customMapSource><name>USGS Topo</name></customMapSource>' > "$pkg/PET-maps/USGS-Topo.xml"
    echo package > "$pkg/key-set-1/pet-device/PET-mac-pet-device.zip"
    mkdir -p "$pkg/tak-server"
    cp "$takf"/* "$pkg/tak-server/"
    sums "$pkg/PET-maps"
    sums "$pkg/key-set-1/pet-device"
}
mksecrets 127.0.0.1
sed -i 's/^PET_GATEWAY_PHONE_KEYS=.*/PET_GATEWAY_PHONE_KEYS=pet-device:Kq7Wz2mN9xR4tB8vL3pY6sD1/' "$sec/secrets.env"
manifest
mkpkg
# D119: build-tak reads the package's four tak.gov files, each checked
# against the kit's mac.env (the guide's 4.7) before up.sh builds.
mv "$pkg/tak-server" "$work/tak-server-aside"
KEEP=1 run build-tak
has "build-tak, no tak-server folder" "FAIL no ~/Downloads/Mac+Android_Bluestack/tak-server/takserver-core_5.8-RELEASE92_all.deb: the package's tak-server folder"
status "build-tak, no tak-server folder" 1
mv "$work/tak-server-aside" "$pkg/tak-server"
echo changed >> "$pkg/tak-server/deb_policy.pol"
KEEP=1 run build-tak
has "build-tak, a changed file" "FAIL ~/Downloads/Mac+Android_Bluestack/tak-server/deb_policy.pol does not match its SHA-256 (the guide, section 4.7)"
status "build-tak, a changed file" 1
cp "$takf/deb_policy.pol" "$pkg/tak-server/deb_policy.pol"
rm -f "$kit/state/colima/tak-dir"
KEEP=1 run build-tak
has "build-tak" "PASS takserver-core_5.8-RELEASE92_all.deb: the package's, its SHA-256 as the guide lists (4.7)"
has "build-tak" "PASS takserver-database_5.8-RELEASE92_all.deb: the package's, its SHA-256 as the guide lists (4.7)"
has "build-tak" "PASS takserver-public-gpg.key: the package's, its SHA-256 as the guide lists (4.7)"
has "build-tak" "PASS deb_policy.pol: the package's, its SHA-256 as the guide lists (4.7)"
has "build-tak" "PASS TAK's two images built with no network"
status "build-tak" 0
[ "$(cat "$kit/state/colima/tak-dir" 2>/dev/null)" = "$pkg/tak-server" ] && ok "build-tak: up.sh was given the package's tak-server folder" ||
    bad "build-tak: up.sh was given ${PET_TAK_DIR:-$(cat "$kit/state/colima/tak-dir" 2>/dev/null)}"
KEEP=1 run down
rm -rf "$sec"
echo x > "$pkg/key-set-1/pet-secrets/.DS_Store"
KEEP=1 run secrets
has "secrets" "PASS the key set's pet-secrets matches its SHA256SUMS (8 files)"
has "secrets" "PASS the key set copied into ~/pet-secrets: only the files its manifest lists, readable by you alone"
has "secrets" "PASS ~/pet-secrets matches its manifest, 8 files, and holds nothing else (D89)"
has "secrets" "PASS the gateway key for pet-device is in ~/pet-secrets (never shown)"
status "secrets" 0
if [ ! -e "$sec/.DS_Store" ] && cmp -s "$sec/secrets.env" "$pkg/key-set-1/pet-secrets/secrets.env" &&
        [ "$(stat -c %a "$sec")" = 700 ] && [ "$(stat -c %a "$sec/secrets.env")" = 644 ] &&
        [ "$(stat -c %a "$sec/tak/mac/files")" = 755 ]; then
    ok "secrets: the listed files only, ~/pet-secrets 700, inside it folders 755 and files 644"
else bad "secrets: $(ls -la "$sec")"; fi
! grep -q Kq7Wz2mN9xR4tB8vL3pY6sD1 "$(last_report secrets)" && ok "secrets: the key not in the report" || bad "secrets: the key in the report"
KEEP=1 run secrets
has "secrets again" "PASS ~/pet-secrets already holds exactly this key set: nothing copied"
status "secrets again" 0
echo changed >> "$pkg/key-set-1/pet-secrets/tls/mac/server.pem"
KEEP=1 run secrets
has "secrets, a changed file" "FAIL the key set's pet-secrets differs from its SHA256SUMS: tls/mac/server.pem: FAILED"
status "secrets, a changed file" 1
mkpkg
KEEP=1 run up PET_FWD_WAIT=0 FAKE_LSOF="$lsof_lo"
echo new > "$pkg/key-set-1/pet-secrets/ca/ca.pem"
sums "$pkg/key-set-1/pet-secrets"
KEEP=1 run secrets
has "secrets, the servers running" "FAIL the servers are running with the old ~/pet-secrets: 'sh pet-mac.sh down' first, then this again"
status "secrets, the servers running" 1
KEEP=1 run down
KEEP=1 run secrets
has "secrets, an old copy" "INFO the previous ~/pet-secrets deleted, so only one copy of the secrets is on this Mac"
status "secrets, an old copy" 0
cmp -s "$sec/ca/ca.pem" "$pkg/key-set-1/pet-secrets/ca/ca.pem" && ok "secrets: the old copy replaced" || bad "secrets: the old copy kept"

phone_reset
rm -f "$P"/pkg-*
KEEP=1 run atak FAKE_ADB_DEVICES="R5CT0001 device" FAKE_SDK=25 FAKE_ANDROID=7.1.1
has "atak, Android 7" "FAIL Android 7.1.1 (API 25): ATAK 5.8 needs Android 8.0 or newer; it stops at its start on older Android"
status "atak, Android 7" 1
KEEP=1 run device FAKE_ADB_DEVICES="R5CT0001 device" FAKE_SDK=25 FAKE_ANDROID=7.1.1
has "device, Android 7" "WARN Android 7.1.1 (API 25): ATAK 5.8 needs Android 8.0 or newer"
KEEP=1 run device FAKE_ADB_DEVICES="R5CT0001 device"
has "device, a fresh phone" "INFO ATAK is not on the phone: 'sh pet-mac.sh atak' (the guide, section 5)"
has "device, a fresh phone" "INFO the plugin is not on the phone yet"
has "device, a fresh phone" "INFO the phone's Location: on; its Wi-Fi: on (read only)"
status "device, a fresh phone" 0
KEEP=1 run plugin FAKE_ADB_DEVICES="R5CT0001 device"
has "plugin, no SHA-256" "FAIL give the plugin's SHA-256 that you were sent separately"
status "plugin, no SHA-256" 1
apk_sha=$(sha256sum "$pkg/ATAK-Plugin-lingualinkledger-1.0-bebad572-5.8.0-civ-debug.apk" | cut -d' ' -f1)
KEEP=1 run plugin "$apk_sha" FAKE_ADB_DEVICES="R5CT0001 device"
has "plugin before ATAK" "FAIL ATAK is not on the phone: 'sh pet-mac.sh atak' first"
status "plugin before ATAK" 1
KEEP=1 run atak FAKE_ADB_DEVICES="R5CT0001 device"
has "atak, no file" "FAIL no ~/Downloads/Mac+Android_Bluestack/atak/atak.apk: the package's atak/atak.apk: unzip the package"
status "atak, no file" 1
# D119: atak.apk from the package's atak folder.
mkdir -p "$pkg/atak"
echo not-the-sdk > "$pkg/atak/atak.apk"
KEEP=1 run atak FAKE_ADB_DEVICES="R5CT0001 device"
has "atak, another file" "FAIL refused: ~/Downloads/Mac+Android_Bluestack/atak/atak.apk is not tak.gov's SDK atak.apk"
has "atak, another file" "unzip the package again (the guide, section 4.2)"
status "atak, another file" 1
[ ! -f "$P/pkg-com.atakmap.app.civ" ] && ok "atak, another file: nothing installed" || bad "atak, another file: installed"
atak_sha=$(sha256sum "$pkg/atak/atak.apk" | cut -d' ' -f1)
KEEP=1 run atak FAKE_ADB_DEVICES="R5CT0001 device" PET_TEST_ATAK_SHA256="$atak_sha"
has "atak" "PASS atak.apk is tak.gov's ATAK-CIV 5.8.0.6 SDK build, by its SHA-256"
has "atak" "PASS ATAK installed"
has "atak" "PASS ATAK 5.8.0.6 (bf63dbe): the SDK build from tak.gov, which loads the plugin"
status "atak" 0
KEEP=1 run atak FAKE_ADB_DEVICES="R5CT0001 device"
has "atak again" "PASS ATAK is already on the phone (5.8.0.6 (bf63dbe)): nothing installed (keep it as it is)"
status "atak again" 0
KEEP=1 run plugin 0000000000000000000000000000000000000000000000000000000000000000 FAKE_ADB_DEVICES="R5CT0001 device"
has "plugin, another SHA-256" "FAIL refused: the plugin's SHA-256 is $apk_sha, not the one you were sent: do not install it"
status "plugin, another SHA-256" 1
[ ! -f "$P/pkg-com.atakmap.android.lingualinkledger.plugin" ] && ok "plugin, another SHA-256: nothing installed" || bad "plugin: installed anyway"
KEEP=1 run plugin "$(echo "$apk_sha" | tr a-f A-F)" FAKE_ADB_DEVICES="R5CT0001 device"
has "plugin, fresh" "INFO no plugin on the phone yet: installing bebad572"
has "plugin, fresh" "PASS the plugin is installed: 1.0 (bebad572) - [5.8.0]"
has "plugin, fresh" "Package Management. Tick Lingua Link Ledger"
status "plugin, fresh" 0
echo "1.0 (db1641df) - [5.8.0]" > "$P/pkg-com.atakmap.android.lingualinkledger.plugin"
KEEP=1 run plugin "$apk_sha" FAKE_ADB_DEVICES="R5CT0001 device"
has "plugin, from App v1" "INFO the plugin on the phone is 1.0 (db1641df) - [5.8.0]: updating it to bebad572 (its records stay on the phone)"
has "plugin, from App v1" "PASS the plugin is installed: 1.0 (bebad572) - [5.8.0]"
status "plugin, from App v1" 0
grep -q -- "install -r $pkg/ATAK-Plugin" "$work/adb-calls" && ok "plugin: adb install -r, over App v1" || bad "plugin: $(grep install "$work/adb-calls")"
KEEP=1 run plugin "$apk_sha" FAKE_ADB_DEVICES="R5CT0001 device"
has "plugin, already bebad572" "PASS the plugin on the phone is already bebad572 (1.0 (bebad572) - [5.8.0]): nothing installed"
status "plugin, already bebad572" 0
KEEP=1 run maps FAKE_ADB_DEVICES="R5CT0001 device"
has "maps" "PASS PET-maps: every file matches its SHA256SUMS (2 files)"
has "maps" "PASS USGS-Imagery.xml: on the phone, the same as the package's"
has "maps" "PASS USGS-Topo.xml: on the phone, the same as the package's"
status "maps" 0
cmp -s "$P/fs/sdcard/atak/imagery/mobile/mapsources/USGS-Topo.xml" "$pkg/PET-maps/USGS-Topo.xml" && ok "maps: in ATAK's mapsources folder" ||
    bad "maps: $(ls -R "$P/fs/sdcard")"
KEEP=1 INPUT='\n' run package FAKE_ADB_DEVICES="R5CT0001 device"
has "package, not imported" "FAIL ATAK has not imported the package (no unpacked copy in atak/tools/datapackage/files): the pushed copy deleted"
status "package, not imported" 1
[ ! -e "$P/fs/sdcard/Download/PET-mac-pet-device.zip" ] && ok "package, not imported: no copy left in Download" || bad "package: a copy left"
KEEP=1 INPUT='s\n' run package FAKE_ADB_DEVICES="R5CT0001 device"
has "package, stopped" "FAIL stopped before the import: the pushed copy deleted from the phone; run this again"
status "package, stopped" 1
# 3.62's fix (D119): s after ATAK has imported it: its unpacked copy goes too.
KEEP=1 INPUT='s\n' run package FAKE_ADB_DEVICES="R5CT0001 device" FAKE_IMPORT=1
has "package, stopped after the import" "FAIL stopped: the pushed copy and ATAK's unpacked copy deleted from the phone; run this again"
status "package, stopped after the import" 1
left=$(cd "$P/fs" && find . -type f \( -path './sdcard/atak/tools/datapackage/*' -o -name 'PET-mac-*.zip' -o -name '*.p12' \) | tr '\n' ' ')
[ -z "$left" ] && ok "package, stopped after the import: no unpacked copy, no .p12 and no pushed copy left (D97)" ||
    bad "package, stopped after the import: left $left"
rm -rf "$P/fs/sdcard/atak/config/prefs"
KEEP=1 INPUT='\n' run package FAKE_ADB_DEVICES="R5CT0001 device" FAKE_IMPORT=1
has "package" "PASS key-set-1/pet-device: its file matches its SHA256SUMS"
has "package" "INFO Android 15 (API 35): the connection package PET-mac-pet-device.zip"
has "package" "PASS PET-mac-pet-device.zip is in the phone's Download folder, as it is in the package"
has "package" "PASS ATAK has imported the package (its unpacked copy found)"
has "package" "PASS no copy of the package, its .p12 files or its passwords is left in the phone's storage (D97)"
status "package" 0
left=$(cd "$P/fs" && find . -type f \( -name '*.zip' -o -name '*.p12' -o -name 'pet-mac.pref' \) | tr '\n' ' ')
[ "$left" = "./sdcard/atak/config/prefs/pet-mac.pref " ] && ok "package: only ATAK's own stripped copy of the .pref left" || bad "package: left $left"
KEEP=1 INPUT='\n' run package FAKE_ADB_DEVICES="R5CT0001 device" FAKE_IMPORT=1 FAKE_SDK=30 FAKE_ANDROID=11
has "package, Android 11" "INFO Android 11 (API 30): the connection package PET-mac-pet-device.zip"
status "package, Android 11" 0
KEEP=1 INPUT='\ny\n' run key FAKE_ADB_DEVICES="R5CT0001 device"
has "key" "PASS the key typed into the phone's box by adb"
has "key" "PASS the plugin has saved the key"
status "key" 0
[ "$(cat "$P/typed")" = Kq7Wz2mN9xR4tB8vL3pY6sD1 ] && ! grep -q Kq7Wz2mN9xR4tB8vL3pY6sD1 "$(last_report key)" && ! echo "$out" | grep -q Kq7Wz2mN9xR4tB8vL3pY6sD1 &&
    ok "key: typed into the phone, never in the report nor on the screen" || bad "key: typed $(cat "$P/typed")"
KEEP=1 INPUT='\nn\n' run key FAKE_ADB_DEVICES="R5CT0001 device"
has "key, not saved" "FAIL the key was not saved: run this again; or 'sh pet-mac.sh key show' shows it, for you to type"
status "key, not saved" 1
KEEP=1 INPUT='\n' run key show
has "key show" "INFO the key is shown below on this screen only, at your request: not in this report, nor written anywhere"
has "key show" "the key for pet-device:   Kq7Wz2mN9xR4tB8vL3pY6sD1"
has "key show" "PASS the screen and Terminal's scrollback cleared"
status "key show" 0
! grep -q Kq7Wz2mN9xR4tB8vL3pY6sD1 "$(last_report key)" && ok "key show: the key on the screen only, not in the report" || bad "key show: in the report"

# --- end and clear-reports
phone_reset
KEEP=1 run up PET_FWD_WAIT=0 FAKE_LSOF="$lsof_lo"
echo "UsbFfs tcp:8089 tcp:8089" > "$work/adb-reverse"
KEEP=1 run end FAKE_ADB_DEVICES="R5CT0001 device" FAKE_RECORDS_FAIL=1
has "end, the list not saved" "FAIL the chain is running but its record list could not be saved (state/records.log): nothing was stopped"
has "end, the list not saved" "NOT SAFE TO CLOSE YET"
status "end, the list not saved" 1
[ -f "$kit/state/colima/containers" ] && [ -f "$kit/state/colima/running" ] && ok "end, the list not saved: nothing stopped" || bad "end: stopped anyway"
KEEP=1 run clear-reports
has "clear-reports" "INFO TAK Server holds 3 reports with a position: deleting TAK's stored data (its certificates are kept)"
has "clear-reports" "PASS TAK Server's reports deleted and TAK started again (state/clear-reports.log)"
has "clear-reports" "PASS TAK Server now holds no report with a position"
status "clear-reports" 0
rm -f "$kit/state/colima/cleared"
KEEP=1 run end FAKE_ADB_DEVICES="R5CT0001 device"
has "end" "PASS the record list saved before anything stopped: records/PET_Records_"
has "end" "(2 records; no positions)"
has "end" "WARN TAK Server holds 3 reports with your phone's real position: to clear them"
has "end" "INFO the phone's links to this Mac removed (adb reverse)"
has "end" "PASS TAK and the ledger group stopped; their volumes kept (state/down.log)"
has "end" "PASS no container left"
has "end" "PASS Colima's VM stopped"
has "end" "READY TO CLOSE: everything is stopped. The phone keeps every record it saved."
status "end" 0
[ ! -e "$work/adb-reverse" ] && ls "$kit"/records/PET_Records_*.txt >/dev/null 2>&1 && ok "end: the links removed, the record list in records/" ||
    bad "end: links $(cat "$work/adb-reverse" 2>&1)"
KEEP=1 run end
has "end again" "INFO the servers are not running: no record list to save"
has "end again" "READY TO CLOSE"
status "end again" 0
KEEP=1 run clear-reports
has "clear-reports, the servers down" "FAIL the servers are not running: 'sh pet-mac.sh up' first, then this again"
status "clear-reports, the servers down" 1

# D111: the whole run on an Intel Mac too: check, start, secrets, up, phone, end.
run check $M26 FAKE_ARCH=x86_64
status "Intel run: check" 0
KEEP=1 run start FAKE_ARCH=x86_64
status "Intel run: start" 0
rm -rf "$sec"
KEEP=1 run secrets FAKE_ARCH=x86_64
status "Intel run: secrets" 0
KEEP=1 run up FAKE_ARCH=x86_64 PET_FWD_WAIT=0 FAKE_LSOF="$lsof_lo"
has "Intel run: up" "PASS the ledger images are loaded, each at its recorded manifest"
status "Intel run: up" 0
phone_reset
KEEP=1 INPUT='\ny\n' run phone FAKE_ARCH=x86_64 FAKE_ADB_DEVICES="R5CT0001 device"
has "Intel run: phone" "READY: the phone is linked and connected."
status "Intel run: phone" 0
KEEP=1 run end FAKE_ARCH=x86_64 FAKE_ADB_DEVICES="R5CT0001 device"
has "Intel run: end" "READY TO CLOSE"
status "Intel run: end" 0
[ -e "$kit/state/docker/loaded-pet_chain_t1-amd64" ] && [ ! -e "$kit/state/docker/loaded-pet_chain_t1-arm64" ] &&
    ok "Intel run: the amd64 ledger images only" || bad "Intel run: $(ls "$kit/state/docker")"
rm -rf "$sec" "$pkg"

run check FAKE_MACOS=15.6 FAKE_MEM_GIB=16 FAKE_CPUS=10 FAKE_FREE_GIB=80
has "macOS 15, 16 GiB" "PASS macOS 15.6: Lima 1.2.3, built for macOS 15 (D84, 2)"
has "macOS 15, 16 GiB" "PASS Colima's VM: 8 GiB of memory"
has "macOS 15, 16 GiB" "PASS Colima's VM: a 60 GiB disk"
has "macOS 15, 16 GiB" "PASS limactl: limactl version 1.2.3"
status "macOS 15, 16 GiB" 0
KEEP=1 run start FAKE_FAIL_LIMA=1.2.3
has "macOS 15, 1.2.3 fails" "FAIL Colima did not start with Lima 1.2.3: see state/colima.log"
status "macOS 15, 1.2.3 fails" 1

run check FAKE_MACOS=14.7 FAKE_MEM_GIB=32 FAKE_CPUS=10 FAKE_FREE_GIB=200
has "macOS 14" "FAIL macOS 14.7: Colima needs macOS 15.0 or later"
status "macOS 14" 1
[ ! -e "$kit/state/bin/colima" ] && ok "macOS 14: nothing unpacked" || bad "macOS 14: tools were unpacked"

# D103, b: an Intel Mac gets the kit's Intel files, VM and images.
run check $M26 FAKE_ARCH=x86_64
has "Intel" "PASS an Intel chip (x86_64): the kit's Intel files (D103, b)"
has "Intel" "INFO unpacked into state/ for x86_64: colima, docker, docker-compose, docker-buildx, Lima 2.1.2"
has "Intel" "PASS limactl: limactl version 2.1.2 x86_64"
has "Intel" "PASS colima version: colima version 0.10.3 (x86_64)"
has "Intel" "PASS docker --version: Docker version 29.9.0, build test-x86_64"
status "Intel" 0
if cmp -s "$kit/state/docker/cli-plugins/docker-compose" "$kit/files/docker-compose-darwin-x86_64" &&
        cmp -s "$kit/state/docker/cli-plugins/docker-buildx" "$kit/files/buildx-v0.38.0.darwin-amd64"; then
    ok "Intel: the x86_64 compose and the amd64 buildx unpacked"
else bad "Intel: compose or buildx is not the Intel one"; fi
KEEP=1 run start FAKE_ARCH=x86_64
has "Intel, start" "PASS ledger image pet/chain:t1-amd64 loaded from images/pet-chain-t1-amd64.tar, its amd64 manifest sha256:c0dx... as recorded"
has "Intel, start" "PASS ledger image pet/gateway:t1-amd64 loaded from images/pet-gateway-t1-amd64.tar, its amd64 manifest sha256:9a7x... as recorded"
has "Intel, start" "PASS base image loaded from images/eclipse-temurin.tar, at its pinned digest"
status "Intel, start" 0
c=$(cat "$kit/state/colima/calls")
case $c in *"start [limactl version 2.1.2 x86_64] --vm-type vz --arch x86_64 --runtime docker --cpu 6 --memory 10 --disk 60 --disk-image $kit/files/ubuntu-24.04-minimal-cloudimg-amd64-docker.raw.gz --mount $kit --ssh-config=false"*)
    ok "Intel, start: Colima for x86_64 with the kit's amd64 disk image" ;;
*) bad "Intel, start: Colima's calls were: $c" ;; esac
if [ ! -e "$kit/state/docker/loaded-pet_chain_t1-arm64" ] && [ ! -e "$kit/state/docker/loaded-pet_gateway_t1-arm64" ]; then
    ok "Intel, start: no arm64 ledger image loaded"
else bad "Intel, start: an arm64 ledger image was loaded"; fi
run check FAKE_MACOS=15.6 FAKE_MEM_GIB=16 FAKE_CPUS=8 FAKE_FREE_GIB=80 FAKE_ARCH=x86_64
has "Intel, macOS 15" "PASS limactl: limactl version 1.2.3 x86_64"
status "Intel, macOS 15" 0
run check $M26 FAKE_ARCH=i386
has "another chip" "FAIL this Mac's chip is i386: the kit is for Apple silicon (arm64) or Intel (x86_64)"
status "another chip" 1
[ ! -e "$kit/state/bin/colima" ] && ok "another chip: nothing unpacked" || bad "another chip: tools were unpacked"

run check FAKE_MACOS=26.0 FAKE_MEM_GIB=12 FAKE_CPUS=8 FAKE_FREE_GIB=200
has "12 GiB" "FAIL too little memory: TAK Server and BlueStacks Air need at least 14 GiB together (this Mac: 12)"
status "12 GiB" 1

run check FAKE_MACOS=26.1 FAKE_MEM_GIB=24 FAKE_CPUS=10 FAKE_FREE_GIB=40
has "40 GiB free" "FAIL too little free space: at least 45 GiB is needed where the kit is (40 free)"
status "40 GiB free" 1

run check $M26 FAKE_PORT_BUSY=8443 FAKE_DOCKER_DESKTOP=1 FAKE_BLOCKALL=enabled
has "busy port" "FAIL in use on this Mac: 8443 (TAK Server and the gateway need them)"
has "Docker Desktop" "WARN Docker Desktop is running: quit it before 'start'"
has "block all" "WARN the firewall blocks all incoming connections"
status "busy port" 1

n=$((n + 1))
kit=$work/case$n/PET-mac-kit
mkdir -p "$(dirname "$kit")"
cp -r "$tpl" "$kit"
echo tampered >> "$kit/files/docker-compose-darwin-aarch64"
KEEP=1 run check $M26
has "tampered" "FAIL kit files differ from SHA256SUMS: files/docker-compose-darwin-aarch64: FAILED"
status "tampered" 1
[ ! -e "$kit/state/bin/colima" ] && ok "tampered: nothing unpacked" || bad "tampered: tools were unpacked"

run check $M26 FAKE_BROKEN_COLIMA=1
has "a tool that will not run" "FAIL colima version: colima: Exec format error"
status "a tool that will not run" 1

KITNAME="PET mac kit" run check $M26
has "a space" "FAIL the kit's folder has spaces or other characters"
status "a space" 1

run start $M26
has "start before check" "FAIL run 'sh pet-mac.sh check' first"
status "start before check" 1

run up $M26
has "up before check" "FAIL run 'sh pet-mac.sh check' and 'start' first"
status "up before check" 1

run check $M26
KEEP=1 run start FAKE_LOADED_DIGEST=sha256:bad
has "a ledger image not as recorded" "FAIL ledger image pet/chain:t1-arm64 from images/pet-chain-t1-arm64.tar: manifest sha256:bad, recorded sha256:c0de"
status "a ledger image not as recorded" 1

# lib.sh (D88, b; Corrections 3.31): on this PC, deploy/ca's scripts load
# pc, then the host they make certificates for; a settings file that
# leaves PET_SECRETS_DIR empty keeps the folder in use, whose hosts/<host>.env
# gives the address. And PET_PUBLISH_ADDR never carries over from one host
# to the next.
mkdir -p "$work/pcsec/hosts"
printf 'PET_BIND_ADDR=%s\nPET_CERT_IPS=%s\n' $A $A > "$work/pcsec/hosts/mac.env"
lib='. "$(dirname "$0")/../scripts/lib.sh"; pet_load "$1"; echo "$PET_SECRETS_DIR $PET_BIND_ADDR $PET_PUBLISH_ADDR $PET_TAK_SERVER_CERT"'
out=$(PET_SECRETS_DIR=$work/pcsec sh -c "$lib" "$here/lib-test" mac 2>&1)
if [ "$out" = "$work/pcsec $A 127.0.0.1 $A" ]; then
    ok "lib.sh: mac loaded after another host keeps its secrets folder, and takes the address from its hosts/mac.env"
else bad "lib.sh, mac after another host: $out"; fi
plat='. "$(dirname "$0")/../scripts/lib.sh"; pet_load mac; echo "$PET_PLATFORM $PET_ARCH"'
out=$(PET_SECRETS_DIR=$work/pcsec PET_MAC_PLATFORM=linux/amd64 sh -c "$plat" "$here/lib-test" 2>&1)
o2=$(PET_SECRETS_DIR=$work/pcsec sh -c "$plat" "$here/lib-test" 2>&1)
if [ "$out" = "linux/amd64 amd64" ] && [ "$o2" = "linux/arm64 arm64" ]; then
    ok "lib.sh: mac.env takes the platform pet-mac.sh sets (Intel: linux/amd64), arm64 without it (D103, b)"
else bad "lib.sh, mac.env's platform: \"$out\", \"$o2\""; fi
out=$(PET_PUBLISH_ADDR=10.9.9.9 sh -c "$lib" "$here/lib-test" pc-arm64 2>&1 | cut -d' ' -f3)
if [ "$out" = 127.0.0.1 ]; then ok "lib.sh: PET_PUBLISH_ADDR does not carry over (pc-arm64: its bind address)"; else
    bad "lib.sh: PET_PUBLISH_ADDR carried over: $out"; fi
# D89, a: with the USB's secrets.env, what up.sh, check.sh and ledger.sh ask
# of pet_secrets is all there, so nothing is written to the Mac's copy.
mksecrets $A
cp "$sec/secrets.env" "$work/secrets-before"
out=$(PET_SECRETS_DIR=$sec sh -c '. "$(dirname "$0")/../scripts/lib.sh"; pet_secrets; pet_secrets PET_GATEWAY_PHONE_KEYS=phone1:' \
    "$here/lib-test" 2>&1)
if cmp -s "$sec/secrets.env" "$work/secrets-before" && [ -z "$out" ]; then
    ok "lib.sh: pet_secrets leaves the USB's secrets.env as it came (D89, a)"
else bad "lib.sh: pet_secrets changed secrets.env: $out"; fi
rm -rf "$sec"

# --- D119, the user's answer 1a: the update from Release 3.3, as the
# guide's section 13 says it. Release 3.3's own pet-mac.sh, mac.env and
# README (git, the tag release-3.3), in a kit at ~/PET-mac-kit with state
# (its VM, the loaded images, a record list), then the 4.0 kit.
repo=$(cd "$here/../.." && pwd)
g() { git -c safe.directory='*' -C "$repo" show "release-3.3:$1" 2>/dev/null; }
if [ -n "$(g deploy/mackit/pet-mac.sh | head -n 1)" ]; then
    tpl33=$work/tpl33/PET-mac-kit
    mkdir -p "$(dirname "$tpl33")"
    cp -r "$tpl" "$tpl33"
    g deploy/mackit/pet-mac.sh > "$tpl33/pet-mac.sh"
    g deploy/hosts/mac.env > "$tpl33/deploy/hosts/mac.env"
    g deploy/mackit/README-for-the-Mac.txt > "$tpl33/README.txt"
    sums "$tpl33"
    grep -q 'tak_files_ok' "$tpl33/pet-mac.sh" && bad "update: the 3.3 kit's pet-mac.sh is not 3.3's" ||
        ok "update: the 3.3 kit, its own pet-mac.sh, mac.env and README (tag release-3.3)"
    mksecrets 127.0.0.1
    sed -i 's/^PET_GATEWAY_PHONE_KEYS=.*/PET_GATEWAY_PHONE_KEYS=pet-device:Kq7Wz2mN9xR4tB8vL3pY6sD1/' "$sec/secrets.env"
    manifest
    mkpkg
    rm -rf "$pkg/tak-server" "$sec"
    kit=$work/PET-mac-kit
    rm -rf "$kit"
    cp -r "$tpl33" "$kit"
    phone_reset
    echo "5.8.0.6 (bf63dbe)" > "$P/pkg-com.atakmap.app.civ"
    echo "1.0 (bebad572) - [5.8.0]" > "$P/pkg-com.atakmap.android.lingualinkledger.plugin"
    for c in "check $M26" start secrets; do KEEP=1 run $c; status "update: the 3.3 kit, $c" 0; done
    KEEP=1 run up PET_FWD_WAIT=0 FAKE_LSOF="$lsof_lo"
    status "update: the 3.3 kit, up" 0
    # 13, step 1: the servers were up, so end (it saves the record list
    # and stops everything, the VM too).
    KEEP=1 run end FAKE_ADB_DEVICES="R5CT0001 device"
    has "update, step 1: end in the 3.3 kit" "READY TO CLOSE"
    status "update, step 1: end in the 3.3 kit" 0
    old_records=$(ls "$kit"/records/PET_Records_*.txt | wc -l)
    cp "$sec/SHA256SUMS" "$work/sec-before"
    vm_before=$(sha256sum "$kit/state/colima/default/colima.yaml" | cut -d' ' -f1)
    # Step 2: the old kit and the old package set aside, nothing deleted.
    mv "$work/PET-mac-kit" "$work/PET-mac-kit-old"
    mv "$pkg" "$pkg-old"
    # Steps 3 and 4: 4.0 unzipped in ~/Downloads (4.2), its kit moved (4.4).
    mkdir -p "$pkg"
    cp -r "$pkg-old/PET-maps" "$pkg-old/key-set-1" "$pkg-old/ATAK-Plugin-lingualinkledger-1.0-bebad572-5.8.0-civ-debug.apk" "$pkg/"
    mkdir -p "$pkg/tak-server"
    cp "$takf"/* "$pkg/tak-server/"
    cp -r "$tpl" "$pkg/PET-mac-kit"
    mv "$pkg/PET-mac-kit" "$work/PET-mac-kit"
    # Step 5: the old kit's state and record lists into the new kit.
    [ -d "$work/PET-mac-kit-old/state" ] && mv "$work/PET-mac-kit-old/state" "$work/PET-mac-kit/"
    [ -d "$work/PET-mac-kit-old/records" ] && mv "$work/PET-mac-kit-old/records" "$work/PET-mac-kit/"
    grep -q tak_files_ok "$kit/pet-mac.sh" && ok "update: ~/PET-mac-kit is now 4.0's kit" || bad "update: the kit is not 4.0's"
    # Step 6: check, start, build-tak, secrets, device; then a demonstration.
    : > "$kit/state/colima/calls"
    KEEP=1 run check $M26
    has "update, 4.0: check" "PASS every kit file matches SHA256SUMS"
    status "update, 4.0: check" 0
    KEEP=1 run start
    has "update, 4.0: start" "PASS base image eclipse-temurin@sha256:51d3... already loaded"
    has "update, 4.0: start" "PASS Colima's VM is running"
    status "update, 4.0: start" 0
    vm_after=$(sha256sum "$kit/state/colima/default/colima.yaml" | cut -d' ' -f1)
    if ! grep -q '^delete' "$kit/state/colima/calls" && [ "$vm_before" = "$vm_after" ]; then
        ok "update, 4.0: start started the 3.3 kit's own VM again (its state moved, nothing deleted or made anew)"
    else bad "update, 4.0: the VM: $(cat "$kit/state/colima/calls")"; fi
    KEEP=1 run build-tak
    has "update, 4.0: build-tak" "PASS deb_policy.pol: the package's, its SHA-256 as the guide lists (4.7)"
    status "update, 4.0: build-tak" 0
    KEEP=1 run secrets
    has "update, 4.0: secrets" "PASS ~/pet-secrets already holds exactly this key set: nothing copied"
    status "update, 4.0: secrets" 0
    cmp -s "$sec/SHA256SUMS" "$work/sec-before" && ok "update, 4.0: ~/pet-secrets as it was (the same key set 1)" ||
        bad "update, 4.0: ~/pet-secrets changed"
    KEEP=1 run device FAKE_ADB_DEVICES="R5CT0001 device"
    has "update, 4.0: device" "PASS ATAK 5.8.0.6 (bf63dbe): the SDK build from tak.gov, which loads the plugin"
    has "update, 4.0: device" "PASS the plugin: 1.0 (bebad572) - [5.8.0], the build this package carries"
    status "update, 4.0: device" 0
    KEEP=1 run up PET_FWD_WAIT=0 FAKE_LSOF="$lsof_lo"
    status "update, 4.0: up" 0
    KEEP=1 run end FAKE_ADB_DEVICES="R5CT0001 device"
    has "update, 4.0: end" "READY TO CLOSE"
    status "update, 4.0: end" 0
    [ "$old_records" -ge 1 ] && [ "$(ls "$kit"/records/PET_Records_*.txt | wc -l)" -gt "$old_records" ] &&
        ok "update, 4.0: the 3.3 kit's record lists kept in records/, the new one beside them" || bad "update: records/"
    # Step 7: once 4.0 works, the old copies deleted (the old package holds key set 1).
    [ ! -e "$work/PET-mac-kit-old/state" ] && ok "update: nothing of the VM left in the old kit's folder" || bad "update: state left"
    rm -rf "$work/PET-mac-kit-old" "$pkg-old"
    [ ! -e "$work/PET-mac-kit-old" ] && [ ! -e "$pkg-old" ] && ok "update, step 7: the old kit and the old package deleted" ||
        bad "update, step 7"
    rm -rf "$sec" "$pkg" "$kit"
else
    echo "INFO update tests skipped: no git, or no tag release-3.3"
fi

echo "PET Mac kit tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
