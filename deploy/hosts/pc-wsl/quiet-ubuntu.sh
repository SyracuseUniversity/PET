#!/bin/sh
# quiet-ubuntu.sh: run once, as root, in this PC's WSL Ubuntu 24.04, with
# WSL's networking off (networkingMode=none in %USERPROFILE%\.wslconfig;
# deploy/README.txt, THIS PC, step 1).
#
# Ubuntu runs background jobs that contact outside services on their own:
# snap refreshes, apt's daily update and unattended upgrades, Ubuntu Pro's
# apt news and ESM cache, the login news, the new-release check, firmware
# metadata and network time. PET contacts nothing outside but its approved
# downloads (D71, 6), so this masks them; apt still works when run by
# hand. It also reports what Docker Desktop's old WSL integration left in
# the distribution (install-docker.sh clears it). Safe to run again.
set -eu

say() { printf '%s\n' "$*"; }
stop() { printf 'STOP: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || stop "run as root: wsl -d Ubuntu -u root -- sh $0"
. /etc/os-release
say "Distribution: $PRETTY_NAME ($VERSION_CODENAME)"
[ "$VERSION_ID" = "24.04" ] || stop "expected Ubuntu 24.04, found $VERSION_ID"

# No way out: no global address and no default route.
command -v ip >/dev/null 2>&1 || stop "ip is missing, so networking cannot be checked"
if ip -o addr show scope global | grep -q . ||
   ip route show default | grep -q .; then
    ip -o addr show scope global >&2 || true
    stop "networking is on: set networkingMode=none in .wslconfig first"
fi
say "Networking: off (no global address, no default route)"

if [ -d /run/systemd/system ]; then
    say "systemd: running"
    mask() { systemctl mask --now "$1" >/dev/null 2>&1 ||
             systemctl mask "$1" >/dev/null; }
else
    say "systemd: not running (masking the unit files only)"
    mask() { systemctl --root=/ mask "$1" >/dev/null; }
fi

UNITS="snapd.service snapd.socket snapd.seeded.service
apt-daily.timer apt-daily.service
apt-daily-upgrade.timer apt-daily-upgrade.service
unattended-upgrades.service
motd-news.timer motd-news.service
ua-timer.timer ua-timer.service apt-news.service esm-cache.service
ubuntu-advantage.service
update-notifier-download.timer update-notifier-download.service
update-notifier-motd.timer update-notifier-motd.service
fwupd-refresh.timer fwupd-refresh.service
systemd-timesyncd.service"

masked=""
absent=""
for u in $UNITS; do
    if [ -e "/usr/lib/systemd/system/$u" ] || [ -L "/etc/systemd/system/$u" ] ||
       [ -e "/etc/systemd/system/$u" ]; then
        mask "$u"
        masked="$masked $u"
    else
        absent="$absent $u"
    fi
done
say "Masked:$masked"
say "Not installed:$absent"

if [ -f /etc/default/motd-news ]; then
    sed -i 's/^ENABLED=.*/ENABLED=0/' /etc/default/motd-news
    say "motd-news: $(grep '^ENABLED=' /etc/default/motd-news)"
fi
if [ -f /etc/update-manager/release-upgrades ]; then
    sed -i 's/^Prompt=.*/Prompt=never/' /etc/update-manager/release-upgrades
    say "release-upgrades: $(grep '^Prompt=' /etc/update-manager/release-upgrades)"
fi
if command -v pro >/dev/null 2>&1; then
    if pro config set apt_news=false >/dev/null 2>&1; then
        say "Ubuntu Pro: apt_news=false"
    else
        say "Ubuntu Pro: apt_news not set (the units above are masked)"
    fi
fi
if dpkg -s popularity-contest >/dev/null 2>&1; then
    sed -i 's/^PARTICIPATE=.*/PARTICIPATE="no"/' /etc/popularity-contest.conf
    say "popularity-contest: PARTICIPATE=no"
fi

say "/etc/wsl.conf:"
if [ -f /etc/wsl.conf ]; then sed 's/^/    /' /etc/wsl.conf; else say "    (none)"; fi

say "Left by Docker Desktop's WSL integration:"
found=0
for p in /usr/bin/* /usr/local/bin/* /usr/local/lib/docker/cli-plugins/* \
         /usr/libexec/docker/cli-plugins/*; do
    [ -L "$p" ] || continue
    t=$(readlink "$p")
    case "$t" in
        /mnt/wsl/docker-desktop*|*"/Program Files/Docker/"*)
            say "    $p -> $t"; found=1 ;;
    esac
done
for c in /root/.docker/config.json /home/*/.docker/config.json; do
    [ -f "$c" ] || continue
    if grep -q desktop "$c"; then
        say "    $c names Docker Desktop's credential helper"; found=1
    fi
done
[ "$found" -eq 1 ] || say "    nothing"
say "Done. Next: wsl --shutdown, remove .wslconfig, then install-docker.sh."
