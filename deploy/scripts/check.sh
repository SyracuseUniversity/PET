#!/bin/sh
# PET (D71, 5; D73, 6): check the tak group on this host and print a report,
# one PASS or FAIL per line, that whoever holds the host can send the user.
# Usage: check.sh <host>. Exits 1 if anything fails.
set -u
. "$(dirname "$0")/lib.sh"
host=${1:?usage: check.sh <host>}
pet_load "$host"
pet_secrets >/dev/null

pass=0
fail=0
ok() { echo "PASS $*"; pass=$((pass + 1)); }
bad() { echo "FAIL $*"; fail=$((fail + 1)); }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

echo "PET check: host $host, $(date -u '+%Y-%m-%d %H:%M:%S UTC'), TAK Server $PET_TAK_VERSION"
# The Docker Engine this host runs, and where (D81): 29.9.0 in this PC's
# WSL, 29.5.2 inside Colima's VM on the Mac. With no daemon, docker info
# still prints the template, its fields empty.
e=$(docker info --format '{{.ServerVersion}} on {{.OperatingSystem}}, kernel {{.KernelVersion}}' 2>/dev/null)
case $e in [0-9]*) ;; *) e="not answering" ;; esac
echo "INFO Docker Engine $e"

# The containers.
health() {
    c=$(pet_compose ps -q "$1")
    [ -n "$c" ] && docker inspect -f '{{.State.Health.Status}}' "$c" 2>/dev/null
}
for s in tak-db takserver; do
    h=$(health "$s" || true)
    if [ "$h" = healthy ]; then ok "$s is healthy"; else bad "$s is ${h:-not running}"; fi
done
c=$(pet_compose ps -a -q tak-schema)
rc=$( [ -n "$c" ] && docker inspect -f '{{.State.ExitCode}}' "$c" 2>/dev/null || echo none)
if [ "$rc" = 0 ]; then ok "TAK's schema tool ran and exited 0"; else bad "TAK's schema tool: exit $rc"; fi
# A TAK service that fails makes the container restart, which "healthy"
# alone would not show (Corrections 3.16).
c=$(pet_compose ps -q takserver)
n=$( [ -n "$c" ] && docker logs "$c" 2>&1 | grep -c 'PET: a TAK service ended')
if [ "$n" = 0 ]; then
    ok "no TAK service has failed since the container was made"
else
    bad "a TAK service failed ${n:-?} time(s) since the container was made"
fi

# What is published: TAK's two ports, on the publish address only (the
# bind address; on the Mac, the VM's 127.0.0.1, D87, 1).
c=$(pet_compose ps -q takserver)
got=$(docker port "$c" 2>/dev/null | LC_ALL=C sort | tr '\n' ' ')
want="8089/tcp -> $PET_PUBLISH_ADDR:$PET_TAK_STREAM_PORT 8443/tcp -> $PET_PUBLISH_ADDR:$PET_TAK_HTTPS_PORT "
if [ "$got" = "$want" ]; then ok "published: 8089 and 8443 on $PET_PUBLISH_ADDR only"; else bad "published: $got"; fi
c=$(pet_compose ps -q tak-db)
if [ -z "$(docker port "$c" 2>/dev/null)" ]; then ok "the database publishes nothing"; else bad "the database publishes a port"; fi

# TLS on both ports: the server certificate, issued by this group's CA,
# for this host's address.
pet_compose exec -T takserver cat certs/files/ca.pem > "$tmp/ca.pem" 2>/dev/null
for p in "$PET_TAK_STREAM_PORT" "$PET_TAK_HTTPS_PORT"; do
    out=$(openssl s_client -connect "$PET_BIND_ADDR:$p" -CAfile "$tmp/ca.pem" \
        -verify_ip "$PET_TAK_SERVER_CERT" -verify_return_error </dev/null 2>&1)
    if echo "$out" | grep -q 'Verify return code: 0 (ok)'; then
        ok "TLS on $PET_BIND_ADDR:$p: TAK's certificate for $PET_TAK_SERVER_CERT, verified"
    else
        bad "TLS on $PET_BIND_ADDR:$p: $(echo "$out" | grep -m1 -E 'verify error|Verify return|errno|refused' || echo 'no answer')"
    fi
done

# The demo CA (D85, 2): TAK's CA is the demo CA, and 8089 takes a phone's
# client certificate from it and refuses a client with none. Each check
# runs where the host holds what it needs.
if [ -f "$PET_SECRETS_DIR/ca/ca.pem" ]; then
    if cmp -s "$tmp/ca.pem" "$PET_SECRETS_DIR/ca/ca.pem"; then
        ok "TAK's CA is the demo CA"
    else
        bad "TAK's CA is not the demo CA: $(openssl x509 -in "$tmp/ca.pem" -noout -subject 2>&1)"
    fi
else
    echo "INFO no demo CA certificate in $PET_SECRETS_DIR/ca: TAK's CA not compared"
fi
ph=$(ls "$PET_SECRETS_DIR/tak/$host/phones/"*.pem 2>/dev/null | head -n 1)
if [ -n "$ph" ] && [ -f "${ph%.pem}.key" ]; then
    n=$(basename "$ph" .pem)
    # Held open 3 s: under TLS 1.3 TAK refuses a client with no
    # certificate only after the handshake (alert 116, certificate
    # required), and greets an accepted one with its TakControl event.
    with=$( (sleep 3) | openssl s_client -connect "$PET_BIND_ADDR:$PET_TAK_STREAM_PORT" \
        -CAfile "$tmp/ca.pem" -cert "$ph" -key "${ph%.pem}.key" -verify_return_error 2>&1)
    without=$( (sleep 3) | openssl s_client -connect "$PET_BIND_ADDR:$PET_TAK_STREAM_PORT" \
        -CAfile "$tmp/ca.pem" -verify_return_error 2>&1)
    if echo "$with" | grep -q '<TakControl>' && ! echo "$with" | grep -qi 'alert'; then
        ok "8089 takes $n's client certificate: TAK greets it (TakControl)"
    else
        bad "8089 with $n's certificate: $(echo "$with" | grep -m1 -iE 'alert|error|errno' || echo 'no greeting')"
    fi
    if echo "$without" | grep -qiE 'alert certificate required|alert handshake failure'; then
        ok "8089 refuses a client with no certificate"
    else
        bad "8089 did not refuse a client with no certificate"
    fi
else
    echo "INFO no phone certificate for $host here: 8089's client certificates not tried"
fi

# TAK's API, with the admin certificate, from inside the container.
v=$(pet_compose exec -T takserver curl -sS --fail --max-time 20 \
    --cert-type P12 --cert certs/files/admin.p12:atakatak --cacert certs/files/ca.pem \
    "https://$PET_TAK_SERVER_CERT:8443/Marti/api/version" 2>&1)
case $v in
    *"$PET_TAK_VERSION"*) ok "TAK's API answers: $v" ;;
    *) bad "TAK's API: $v" ;;
esac

# The database: PostGIS, and TAK's schema.
g=$(pet_compose exec -T tak-db psql -U postgres -d cot -Atc 'select postgis_lib_version()' 2>&1)
case $g in 3.6.4*) ok "PostGIS $g in the cot database" ;; *) bad "PostGIS: $g" ;; esac
t=$(pet_compose exec -T tak-db psql -U postgres -d cot -Atc \
    "select count(*) from information_schema.tables where table_schema = 'public'" 2>&1)
case $t in "" | 0 | *[!0-9]*) bad "TAK's tables in cot: $t" ;; *) ok "$t tables in cot" ;; esac

# This PC only: WSL's clock against Windows' (time sync is off in WSL's
# Ubuntu, Corrections 3.11).
if grep -qi microsoft /proc/version 2>/dev/null; then
    ps=/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe
    w=$("$ps" -NoProfile -Command '[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()' 2>/dev/null | tr -d '\r')
    l=$(date -u +%s)
    d=$((l - w))
    [ "$d" -lt 0 ] && d=$((-d))
    if [ "$d" -le 5 ]; then ok "WSL's clock is within ${d}s of Windows'"; else bad "WSL's clock is ${d}s from Windows'"; fi
fi

# For sizing (the Mac kit, D74, 2): the memory TAK sees, and its heaps.
c=$(pet_compose ps -q takserver)
m=$(docker exec "$c" uname -m)
echo "INFO the containers' machine: $m ($PET_PLATFORM)"
echo "INFO memory the containers see: $(docker exec "$c" awk '/MemTotal/ {printf "%.1f GB", $2/1048576}' /proc/meminfo)"
echo "INFO TAK's heaps (MB): $(docker logs "$c" 2>&1 | grep -E '^(CONFIG|MESSAGING|API)_MAX_HEAP' | tail -3 | tr '\n' ' ')"

echo "PET check: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
