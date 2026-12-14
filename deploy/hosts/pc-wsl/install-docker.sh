#!/bin/sh
# install-docker.sh: run once, as root, in this PC's WSL Ubuntu 24.04,
# after quiet-ubuntu.sh, with WSL's networking back on (deploy/README.txt,
# THIS PC, step 2).
#
# Installs Docker Engine from Docker's signed apt repository at the
# versions D72 pinned (each published before 10 Oct 2026), and Docker's
# Ubuntu dependencies (iptables, nftables) and QEMU's static user-mode
# emulators (for the arm64 smoke tests) from Ubuntu's archive as it stood
# at the start of 10 Oct 2026, through Ubuntu's snapshot service. Before
# installing Docker it asks apt what it would install, and stops if that
# is anything but Docker's five packages. Contacts only download.docker.com and
# Ubuntu's archive (archive.ubuntu.com, security.ubuntu.com,
# snapshot.ubuntu.com). Published ports default to 127.0.0.1 (D71, 6).
# Stops at the first surprise, and prints every version it installed.
set -eu

SNAPSHOT=20261010T000000Z
DOCKER_KEY_URL=https://download.docker.com/linux/ubuntu/gpg
DOCKER_KEY_FPR=9DC858229FC7DD38854AE2D88D81803C0EBFCD88
DOCKER_REPO=https://download.docker.com/linux/ubuntu
V_DOCKER=5:29.9.0-1~ubuntu.24.04~noble
V_CONTAINERD=2.4.1-2~ubuntu.24.04~noble
V_BUILDX=0.38.0-1~ubuntu.24.04~noble
V_COMPOSE=5.6.0-1~ubuntu.24.04~noble

say() { printf '%s\n' "$*"; }
stop() { printf 'STOP: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || stop "run as root: wsl -d Ubuntu -u root -- sh $0"
. /etc/os-release
[ "$VERSION_ID" = "24.04" ] || stop "expected Ubuntu 24.04, found $VERSION_ID"
ip route show default | grep -q . ||
    stop "no default route: is networkingMode=none still in .wslconfig?"
[ -d /run/systemd/system ] ||
    stop "systemd is not running ([boot] systemd=true in /etc/wsl.conf)"
for c in curl gpg; do
    command -v "$c" >/dev/null 2>&1 || stop "$c is missing"
done
[ -e /etc/apt/sources.list.d/docker.list ] &&
    stop "Docker's apt source is already set up; nothing done"

say "== 0. Docker Desktop's leftovers (its links only)"
for p in /usr/bin/* /usr/local/bin/* /usr/local/lib/docker/cli-plugins/* \
         /usr/libexec/docker/cli-plugins/*; do
    [ -L "$p" ] || continue
    t=$(readlink "$p")
    case "$t" in
        /mnt/wsl/docker-desktop*|*"/Program Files/Docker/"*)
            rm -f "$p"; say "removed $p -> $t" ;;
    esac
done
for c in /root/.docker/config.json /home/*/.docker/config.json; do
    [ -f "$c" ] || continue
    if grep -q desktop "$c"; then
        mv "$c" "$c.docker-desktop"
        say "moved aside $c (it named Docker Desktop's credential helper)"
    fi
done

say "== 1. Docker's Ubuntu dependencies and qemu-user-static, at $SNAPSHOT"
apt-get -q --snapshot "$SNAPSHOT" update
apt-get -q -y --snapshot "$SNAPSHOT" install --no-install-recommends \
    iptables nftables qemu-user-static

say "== 2. Docker's apt repository, its key checked by fingerprint"
tmpkey=$(mktemp)
curl -fsSL --proto '=https' --tlsv1.2 "$DOCKER_KEY_URL" -o "$tmpkey"
keys=$(gpg --show-keys --with-colons "$tmpkey" 2>/dev/null | grep -c '^pub:' || true)
fpr=$(gpg --show-keys --with-colons "$tmpkey" 2>/dev/null |
      awk -F: '$1 == "fpr" { print $10; exit }')
[ "$keys" = 1 ] || stop "Docker's key file holds $keys keys, not 1"
[ "$fpr" = "$DOCKER_KEY_FPR" ] ||
    stop "Docker's key has fingerprint $fpr, not $DOCKER_KEY_FPR"
install -m 0755 -d /etc/apt/keyrings
install -m 0644 "$tmpkey" /etc/apt/keyrings/docker.asc
rm -f "$tmpkey"
say "key $fpr"
echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/docker.asc] $DOCKER_REPO noble stable" \
    > /etc/apt/sources.list.d/docker.list
# Only Docker's list is fetched, so Ubuntu's stay at the snapshot.
apt-get -q update -o Dir::Etc::sourcelist=sources.list.d/docker.list \
    -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0

say "== 3. Docker Engine, at the pinned versions"
for spec in "docker-ce $V_DOCKER" "docker-ce-cli $V_DOCKER" \
            "containerd.io $V_CONTAINERD" "docker-buildx-plugin $V_BUILDX" \
            "docker-compose-plugin $V_COMPOSE"; do
    set -- $spec
    apt-cache madison "$1" | awk '{ print $3 }' | grep -Fqx "$2" ||
        stop "$1 $2 is not in Docker's repository"
done
PINS="docker-ce=$V_DOCKER docker-ce-cli=$V_DOCKER containerd.io=$V_CONTAINERD
docker-buildx-plugin=$V_BUILDX docker-compose-plugin=$V_COMPOSE"
# Anything else apt would install here would come from Ubuntu's current
# lists, not the snapshot (found 24 Oct: Docker 29 needs nftables).
extra=$(apt-get -s -q install --no-install-recommends $PINS |
        awk '$1 == "Inst" { print $2 }' |
        grep -v -x -E 'docker-ce|docker-ce-cli|containerd\.io|docker-buildx-plugin|docker-compose-plugin' ||
        true)
[ -z "$extra" ] || stop "apt would also install:" $extra
mkdir -p /etc/docker
[ -e /etc/docker/daemon.json ] && stop "/etc/docker/daemon.json already exists"
cat > /etc/docker/daemon.json <<'EOF'
{
  "ip": "127.0.0.1",
  "features": { "containerd-snapshotter": true }
}
EOF
apt-get -q -y install --no-install-recommends $PINS
apt-mark hold docker-ce docker-ce-cli containerd.io docker-buildx-plugin \
    docker-compose-plugin >/dev/null
systemctl restart docker

say "== 4. QEMU's arm64 emulator, registered for containers"
if [ ! -e /proc/sys/fs/binfmt_misc/qemu-aarch64 ]; then
    conf=$(ls /usr/lib/binfmt.d/qemu-aarch64*.conf 2>/dev/null | head -n 1)
    [ -n "$conf" ] || stop "no binfmt.d file for qemu-aarch64"
    /usr/lib/systemd/systemd-binfmt "$conf"
fi
grep -q '^enabled' /proc/sys/fs/binfmt_misc/qemu-aarch64 ||
    stop "qemu-aarch64 is registered but not enabled"
grep -q '^flags:.*F' /proc/sys/fs/binfmt_misc/qemu-aarch64 ||
    stop "qemu-aarch64 lacks the F flag, so containers cannot use it"
sed -n '1,4p' /proc/sys/fs/binfmt_misc/qemu-aarch64

say "== 5. The docker group"
u=$(getent passwd 1000 | cut -d: -f1)
if [ -n "$u" ]; then usermod -aG docker "$u"; say "added $u"; fi

say "== Installed"
dpkg-query -W -f='${Package} ${Version}\n' docker-ce docker-ce-cli \
    containerd.io docker-buildx-plugin docker-compose-plugin iptables \
    nftables qemu-user-static
docker version --format 'Engine {{.Server.Version}}, client {{.Client.Version}}'
docker buildx version
docker compose version
docker info --format 'Storage driver {{.Driver}} {{.DriverStatus}}'
say "Done."
