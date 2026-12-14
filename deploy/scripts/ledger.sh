#!/bin/sh
# PET (B2, S4; B1, S5): the ledger group on this host: the chain, Hardhat's
# node with PET_Contract, and the gateway with its dashboard.
# Usage: ledger.sh <host> build|up|check|down
#   build  this PC only (PET_LEDGER_DOWNLOADS set): the chain and gateway
#          images for the host's platform, from this checkout (any further
#          arguments, such as --no-cache, go to docker compose build). npm
#          ci reaches registry.npmjs.org, and pip pypi.org; the compile and
#          the smoke test run with no network (deploy/ledger/
#          Dockerfile.chain, Dockerfile.gateway).
#   up     starts the chain and, unless PET_Contract's recorded address
#          already holds its code, deploys it (a Hardhat chain keeps
#          nothing across a restart) and records the address and the ABI
#          in the state volume, with the deploy block that names this run
#          of the chain (D94); then copies the host's server certificate
#          into the gateway's volume and starts the gateway (HTTPS), made
#          again after a fresh deploy so its guard sees the new run
#   check  one PASS or FAIL per line; exits 1 if anything fails
#   down   stops it; the volumes are kept
# D99, D100 (Corrections 3.41, 3.44): with PET_CHAIN=sepolia in the host's
# settings (Hardhat when none is named), up starts no chain and deploys
# nothing: it copies the committed deployment record and the chain image's
# PET_Contract artifact into the Sepolia state volume and starts the
# gateway-sepolia service, which contacts the one access point the
# settings name; check runs Sepolia's checks; and
#   deploy-sepolia   PET_Contract to Sepolia, once, at the user's word: it
#                    refuses if the record (PET_SEPOLIA_DEPLOYMENT) exists,
#                    and writes it once the deploy block is final
#   deploy-sepolia --finish <tx>   D106: sends nothing; finishes the deploy
#                    already sent as <tx> (its record not yet written)
# The Sepolia key and the access point's key are never made here.
#   switch hardhat|sepolia   D106: the host between the two chains, with
#          nothing changed on the phone: both gateways answer at the same
#          address and port (5443, over adb reverse on this PC) with the
#          same server certificate. It stops the other chain's gateway and
#          the dashboard, writes PET_CHAIN in $PET_SECRETS_DIR/hosts/
#          <host>.env (which lib.sh reads after the settings, so the repo
#          is untouched; its other lines are kept), then runs up and check.
#          The Hardhat chain itself keeps running beside Sepolia's gateway,
#          so switching back finds the same run of the chain, its records
#          and its deploy block (/health's chain_run) unchanged; down stops
#          it, and the next up is a fresh chain.
set -eu
. "$(dirname "$0")/lib.sh"
usage="usage: ledger.sh <host> build|up|check|down|deploy-sepolia|switch hardhat|sepolia"
host=${1:?$usage}
cmd=${2:?$usage}
shift 2
pet_load "$host"
# GW-01 (D72, 4): the phones' write keys, as name:key pairs; one is made
# for the first phone if there is none.
pet_secrets PET_GATEWAY_PHONE_KEYS=phone1:
: "${PET_LEDGER_PROJECT:=pet-ledger}"
: "${PET_LEDGER_TAG:=dev}"
: "${PET_CHAIN_PORT:=8545}"
# Only a build reads the solc folder; compose wants the name set.
PET_SOLC_DIR=${PET_LEDGER_DOWNLOADS:-/nonexistent}/solc-0.8.28
export PET_LEDGER_PROJECT PET_LEDGER_TAG PET_CHAIN_PORT PET_SOLC_DIR
image=pet/chain:$PET_LEDGER_TAG-$PET_ARCH
state=/pet/state/deployment.json
# The host's server certificate and key (ca/issue-server-cert.sh) and the
# demo CA's certificate, outside the repo.
tls=$PET_SECRETS_DIR/tls/$host
ca=$PET_SECRETS_DIR/ca/ca.pem
gw=https://$PET_BIND_ADDR:$PET_GATEWAY_PORT
# Compose builds through buildx bake, which reads a Dockerfile outside
# its build context only from under the current directory: the chain's
# Dockerfile is in deploy/ledger, its context witec-demo-main, so run
# from the repo's root, whatever the caller's directory (Corrections 3.19).
cd "$PET_DEPLOY/.."

# D100: the "sepolia" profile is always named, so down stops every
# service; up and run name their services. A host's settings may add a
# compose file (PET_LEDGER_COMPOSE_EXTRA): only the test host does
# (hosts/sepolia-mock.env), to put a mock in Sepolia's place.
pet_ledger() {
    if [ -n "${PET_LEDGER_COMPOSE_EXTRA:-}" ]; then
        docker compose -p "$PET_LEDGER_PROJECT" --profile sepolia \
            -f "$PET_DEPLOY/ledger/compose.yaml" -f "$PET_LEDGER_COMPOSE_EXTRA" "$@"
    else
        docker compose -p "$PET_LEDGER_PROJECT" --profile sepolia \
            -f "$PET_DEPLOY/ledger/compose.yaml" "$@"
    fi
}

# D100: Sepolia's two secrets must already be in the secrets file: the key
# is made only at the user's word, the access point's key by its sign-up.
sepolia_secrets() {
    [ -n "${PET_SEPOLIA_PRIVATE_KEY:-}" ] ||
        pet_die "no PET_SEPOLIA_PRIVATE_KEY in $PET_SECRETS_DIR/secrets.env (made only at the user's word: Corrections 3.41, 4)"
    if [ "${PET_SEPOLIA_RPC:-}" = alchemy ] && [ -z "${PET_SEPOLIA_RPC_KEY:-}" ]; then
        pet_die "no PET_SEPOLIA_RPC_KEY in $PET_SECRETS_DIR/secrets.env for Alchemy"
    fi
    [ -n "${PET_SEPOLIA_ACCOUNT:-}" ] || pet_die "no PET_SEPOLIA_ACCOUNT in hosts/$host.env"
}

# D100: PET_Contract's artifact out of the chain image, into a folder.
artifact_out() {
    cid=$(docker create --platform "$PET_PLATFORM" "$image") ||
        pet_die "no image $image: ledger.sh $host build first"
    rc=0
    docker cp "$cid:/app/artifacts/contracts/PET_Contract.sol/PET_Contract.json" \
        "$1/PET_Contract.json" >/dev/null 2>&1 || rc=1
    docker rm "$cid" >/dev/null
    [ "$rc" -eq 0 ] || pet_die "no PET_Contract artifact in $image"
    # Readable by the gateway's own user in the container (mktemp's folder
    # is private); the artifact is public.
    chmod 755 "$1"
    chmod 644 "$1/PET_Contract.json"
}

# The server certificate into the gateway's own volume, as root in a
# one-off container of the named gateway service: the certificates
# readable by all, the key by the gateway's user only.
tls_in() {
    for f in "$tls/server.pem" "$tls/server.key" "$ca"; do
        [ -f "$f" ] ||
            pet_die "no $f: run deploy/ca/issue-server-cert.sh $host first"
    done
    pet_ledger run --rm --no-deps -T --user 0 --entrypoint sh \
        -v "$tls:/in/tls:ro" -v "$PET_SECRETS_DIR/ca:/in/ca:ro" "$1" -c '
set -e
install -m 0444 /in/tls/server.pem /in/ca/ca.pem /pet/tls/
install -m 0400 -o pet -g pet /in/tls/server.key /pet/tls/'
    echo "ok   the server certificate for $host is in the gateway's volume"
}

# D102: the read-only dashboard, plain HTTP on this host's 127.0.0.1 only,
# for its own browser (no certificate warning); made again after either
# gateway, whichever runs.
dash=http://127.0.0.1:${PET_DASHBOARD_PORT:-5480}
dashboard_up() {
    pet_ledger up -d --force-recreate dashboard
    wait_gateway dashboard
    echo "ok   the dashboard, read-only, in this host's own browser: $dash/dashboard"
}

# D102: the dashboard's checks, the same on both chains.
dashboard_check() {
    d=$(pet_ledger ps -q dashboard)
    h=
    [ -n "$d" ] && h=$(docker inspect -f '{{.State.Health.Status}}' "$d")
    if [ "$h" = healthy ]; then ok "the dashboard is healthy"; else bad "the dashboard is ${h:-not running}"; fi
    got=$(docker port "$d" 2>/dev/null | tr '\n' ' ')
    if [ "$got" = "5480/tcp -> 127.0.0.1:${PET_DASHBOARD_PORT:-5480} " ]; then
        ok "the dashboard: published on 127.0.0.1 only, plain HTTP"
    else
        bad "the dashboard published: $got"
    fi
    page=$(curl -sS --max-time 30 -w ' HTTP %{http_code}' "$dash/dashboard" 2>&1)
    dh=$(curl -sS --max-time 30 "$dash/health" 2>&1)
    run=$(echo "$dh" | sed -n 's/.*"chain_run":"\(0x[0-9a-f]*\)".*/\1/p')
    # D108: the page's title, PET Dashboard (was Timber Chain of Custody).
    case $page in
        *"<title>PET Dashboard</title>"*" HTTP 200")
            if [ -n "$run" ] && echo "$j" | grep -q "\"chain_run\":\"$run\""; then
                ok "the dashboard over HTTP: its page, and /health the same run as the HTTPS API"
            else
                bad "the dashboard's /health: $dh"
            fi ;;
        *) bad "the dashboard's page: $(echo "$page" | tail -c 200)" ;;
    esac
    w=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 30 -H 'content-type: application/json' \
        -d '{"fileHash":"0x0000000000000000000000000000000000000000000000000000000000000001"}' \
        "$dash/create-record" 2>&1)
    o=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 30 "$dash/check-pending" 2>&1)
    if [ "$w" = 405 ] && [ "$o" = 404 ]; then
        ok "the dashboard is read-only: a write 405, another path 404"
    else
        bad "the dashboard let through: a write HTTP $w, /check-pending HTTP $o"
    fi
}

# Wait until the named gateway service is healthy; its log if it stops.
wait_gateway() {
    c=$(pet_ledger ps -q "$1")
    wait=${PET_GATEWAY_UP_WAIT_MIN:-3}
    i=0
    while :; do
        s=$(docker inspect -f '{{.State.Status}} {{.State.Health.Status}}' "$c")
        case $s in
            "running healthy") break ;;
            restarting* | exited*)
                docker logs --tail 20 "$c"
                pet_die "the gateway stopped (its log above): the guard?" ;;
        esac
        i=$((i + 1))
        [ $i -le $((wait * 12)) ] ||
            pet_die "the gateway is not healthy after $wait minutes"
        sleep 5
    done
}

# Exits 0 if the recorded address holds code on the running chain.
deployed() {
    pet_ledger exec -T chain node -e '
const fs = require("fs");
const f = process.env.PET_DEPLOYMENT_FILE;
if (!fs.existsSync(f)) process.exit(1);
const a = JSON.parse(fs.readFileSync(f, "utf8")).address;
fetch("http://127.0.0.1:8545", {method: "POST",
  headers: {"content-type": "application/json"},
  body: JSON.stringify({jsonrpc: "2.0", id: 1, method: "eth_getCode",
    params: [a, "latest"]})})
  .then((r) => r.json())
  .then((j) => process.exit(j.result && j.result !== "0x" ? 0 : 1),
        () => process.exit(1));' >/dev/null 2>&1
}

case $cmd in
build)
    [ -n "${PET_LEDGER_DOWNLOADS:-}" ] ||
        pet_die "no PET_LEDGER_DOWNLOADS: images are built on this PC only"
    pet_sha256_check "$PET_LEDGER_DOWNLOADS" ||
        pet_die "the ledger downloads fail their SHA256SUMS"
    echo "ok   $PET_LEDGER_DOWNLOADS matches its SHA256SUMS"
    pet_ledger build "$@" chain gateway
    echo "ok   built $image and pet/gateway:$PET_LEDGER_TAG-$PET_ARCH"
    ;;
up)
    if [ "$PET_CHAIN" = sepolia ]; then
        # D100: one gateway at a time on a host; Sepolia's alone. D106:
        # the Hardhat chain may keep running behind it (switch), unused.
        sepolia_secrets
        [ -z "$(pet_ledger ps -q gateway)" ] ||
            pet_die "the Hardhat gateway is running: ledger.sh $host switch sepolia, or down first (one gateway at a time)"
        [ -z "$(pet_ledger ps -q chain)" ] ||
            echo "INFO the Hardhat chain keeps running, unused, for the switch back (D106)"
        dep=${PET_SEPOLIA_DEPLOYMENT:-$PET_DEPLOY/ledger/sepolia-deployment.json}
        [ -f "$dep" ] ||
            pet_die "no $dep: PET_Contract is not on Sepolia yet (ledger.sh $host deploy-sepolia, at the user's word)"
        art=$(mktemp -d)
        artifact_out "$art"
        pet_ledger run --rm --no-deps -T --user 0 --entrypoint sh \
            -v "$dep:/in/deployment.json:ro" -v "$art:/in/art:ro" \
            -v "${PET_LEDGER_PROJECT}_sepolia-state:/out" gateway-sepolia -c '
set -e
install -m 0444 /in/deployment.json /out/deployment.json
install -m 0444 /in/art/PET_Contract.json /out/PET_Contract.json'
        rm -rf "$art"
        echo "ok   the Sepolia deployment record and PET_Contract's ABI are in the state volume"
        tls_in gateway-sepolia
        t0=$(date +%s)
        # Made again at each up, so its guard runs on what was just copied.
        pet_ledger up -d --force-recreate gateway-sepolia
        wait_gateway gateway-sepolia
        echo "ok   the Sepolia gateway is up, $(( $(date +%s) - t0 )) s after its start, via $PET_SEPOLIA_RPC"
        dashboard_up
        exit 0
    fi
    [ -z "$(pet_ledger ps -q gateway-sepolia)" ] ||
        pet_die "the Sepolia gateway is running: ledger.sh $host down first (one chain at a time)"
    t0=$(date +%s)
    pet_ledger up -d chain
    c=$(pet_ledger ps -q chain)
    wait=${PET_CHAIN_UP_WAIT_MIN:-10}
    i=0
    until [ "$(docker inspect -f '{{.State.Health.Status}}' "$c")" = healthy ]; do
        i=$((i + 1))
        if [ $i -gt $((wait * 12)) ]; then
            pet_die "the chain is not healthy after $wait minutes"
        fi
        sleep 5
    done
    echo "ok   the chain is up, $(( $(date +%s) - t0 )) s after the start"
    fresh=
    if deployed; then
        echo "ok   PET_Contract is already deployed on this chain"
    else
        pet_ledger exec -T chain npx hardhat run --no-compile \
            --network localhost scripts/deploy.js
        fresh=1
    fi
    pet_ledger exec -T chain cat "$state"
    echo
    # The gateway reads PET_Contract's ABI beside its address: the chain
    # image's own artifact, so the two always match (B1).
    pet_ledger exec -T chain cp \
        artifacts/contracts/PET_Contract.sol/PET_Contract.json /pet/state/
    tls_in gateway
    t0=$(date +%s)
    if [ -n "$fresh" ]; then
        # A fresh deploy is a new run of the chain (D94): a gateway left
        # running from before holds the old run, and its guard ran only at
        # its start, so it is made again (3.38, A+).
        pet_ledger up -d --force-recreate gateway
    else
        pet_ledger up -d gateway
    fi
    wait_gateway gateway
    echo "ok   the gateway is up, $(( $(date +%s) - t0 )) s after its start: $gw (the phones' API)"
    dashboard_up
    ;;
deploy-sepolia)
    # D100 (Corrections 3.41, 5): once, at the user's word.
    [ "$PET_CHAIN" = sepolia ] || pet_die "deploy-sepolia needs PET_CHAIN=sepolia in hosts/$host.env"
    sepolia_secrets
    dep=${PET_SEPOLIA_DEPLOYMENT:-$PET_DEPLOY/ledger/sepolia-deployment.json}
    [ ! -e "$dep" ] || pet_die "$dep exists: PET_Contract is deployed to Sepolia once only"
    # D106: --finish <transaction> sends nothing: it finishes a deploy
    # already sent whose record was not written (deploy_sepolia.py).
    fin=
    if [ "${1:-}" = --finish ]; then
        case ${2:-} in
            0x????????????????????????????????????????????????????????????????) fin=$2 ;;
            *) pet_die "usage: ledger.sh $host deploy-sepolia [--finish <the deploy's transaction hash>]" ;;
        esac
    fi
    art=$(mktemp -d)
    artifact_out "$art"
    out=$(pet_ledger run --rm --no-deps -T -v "$art:/in:ro" --entrypoint python \
        gateway-sepolia deploy_sepolia.py /in/PET_Contract.json ${fin:+--finish "$fin"}) || {
        rm -rf "$art"
        pet_die "PET_Contract was not deployed (above)"
    }
    rm -rf "$art"
    rec=$(printf '%s\n' "$out" | sed -n 's/^PET-DEPLOYMENT: //p' | tail -n 1)
    [ -n "$rec" ] || pet_die "the deploy printed no record: $out"
    printf '%s\n' "$rec" > "$dep.part"
    mv "$dep.part" "$dep"
    echo "ok   PET_Contract is on Sepolia, final; its record: $dep (commit it)"
    ;;
check)
    if [ "$PET_CHAIN" = sepolia ]; then
        set +e
        pass=0
        fail=0
        ok() { echo "PASS $*"; pass=$((pass + 1)); }
        bad() { echo "FAIL $*"; fail=$((fail + 1)); }
        dep=${PET_SEPOLIA_DEPLOYMENT:-$PET_DEPLOY/ledger/sepolia-deployment.json}
        echo "PET ledger check (Sepolia, via $PET_SEPOLIA_RPC): host $host, $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
        if [ -z "$(pet_ledger ps -q gateway)" ]; then
            ok "no Hardhat gateway runs (one gateway at a time)"
        else
            bad "the Hardhat gateway runs beside Sepolia's"
        fi
        [ -z "$(pet_ledger ps -q chain)" ] ||
            echo "INFO the Hardhat chain keeps running, unused, for the switch back (D106)"
        g=$(pet_ledger ps -q gateway-sepolia)
        h=
        [ -n "$g" ] && h=$(docker inspect -f '{{.State.Health.Status}}' "$g")
        if [ "$h" = healthy ]; then ok "the Sepolia gateway is healthy"; else bad "the Sepolia gateway is ${h:-not running}"; fi
        got=$(docker port "$g" 2>/dev/null | tr '\n' ' ')
        if [ "$got" = "5443/tcp -> $PET_PUBLISH_ADDR:$PET_GATEWAY_PORT " ]; then
            ok "published: 5443 on $PET_PUBLISH_ADDR only"
        else
            bad "published: $got"
        fi
        a=$(sed -n 's/.*"address": *"\(0x[0-9a-fA-F]*\)".*/\1/p' "$dep" 2>/dev/null)
        r=$(sed -n 's/.*"deployBlockHash": *"\(0x[0-9a-fA-F]*\)".*/\1/p' "$dep" 2>/dev/null)
        j=$(curl -sS --max-time 30 --cacert "$ca" "$gw/health" 2>&1)
        if echo "$j" | grep -q '"connected":true' && echo "$j" | grep -q '"chain_id":11155111' &&
            echo "$j" | grep -q "\"contract_address\":\"$a\""; then
            ok "HTTPS, verified for $PET_BIND_ADDR: /health connected, chain 11155111, PET_Contract at $a"
        else
            bad "/health over HTTPS: $j"
        fi
        if [ -n "$r" ] && echo "$j" | grep -qi "\"chain_run\":\"$r\""; then
            ok "/health reports the recorded deploy block's hash $(echo "$r" | cut -c1-14)..."
        else
            bad "the run: recorded ${r:-none}; /health: $j"
        fi
        if echo "$j" | grep -qi "\"account\":\"$PET_SEPOLIA_ACCOUNT\""; then
            ok "the gateway writes as this host's account, $PET_SEPOLIA_ACCOUNT"
        else
            bad "the gateway's account is not PET_SEPOLIA_ACCOUNT ($PET_SEPOLIA_ACCOUNT)"
        fi
        bal=$(echo "$j" | sed -n 's/.*"eth_balance":\([0-9.eE+-]*\).*/\1/p')
        low=$(awk -v b="${bal:-0}" -v m="$PET_SEPOLIA_MIN_BALANCE" 'BEGIN { print (b < 3 * m) ? 1 : 0 }')
        echo "INFO the balance: ${bal:-?} ETH (the minimum $PET_SEPOLIA_MIN_BALANCE)"
        [ "$low" = 0 ] || echo "WARN the balance is below three times the minimum: fund the account"
        if [ -z "${PET_EXPLORER_URL:-}" ] || echo "$j" | grep -q "\"explorer_url\":\"$PET_EXPLORER_URL\""; then
            ok "the dashboard's Etherscan links: ${PET_EXPLORER_URL:-none}"
        else
            bad "explorer_url: $j"
        fi
        codes=
        for key in "" "not-a-phone-key-0123456789"; do
            codes="$codes $(curl -sS -o /dev/null -w '%{http_code}' --max-time 30 \
                --cacert "$ca" -H 'content-type: application/json' -H "X-PET-Key: $key" \
                -d '{"fileHash":"0x0000000000000000000000000000000000000000000000000000000000000001"}' \
                "$gw/create-record" 2>&1)"
        done
        if [ "$codes" = " 401 401" ]; then ok "a write with no key or a wrong one: 401"; else bad "writes without a key: HTTP$codes"; fi
        e=$(curl -sS --max-time 30 --cacert "$ca" -w ' HTTP %{http_code}' "$gw/get-record?recordId=x" 2>&1)
        case $e in
            *Traceback* | *Werkzeug* | *ebugger* | *"<html"* | *Bearer*) bad "an error shows too much: $e" ;;
            *'"success":false'*' HTTP 500') ok "an error is a plain JSON 500" ;;
            *) bad "an error: $e" ;;
        esac
        dashboard_check
        echo "PET ledger check: $pass passed, $fail failed"
        [ "$fail" -eq 0 ]
        exit
    fi
    set +e
    pass=0
    fail=0
    ok() { echo "PASS $*"; pass=$((pass + 1)); }
    bad() { echo "FAIL $*"; fail=$((fail + 1)); }
    now=$(date -u '+%Y-%m-%d %H:%M:%S UTC')
    echo "PET ledger check: host $host, $now, $image"
    c=$(pet_ledger ps -q chain)
    h=
    [ -n "$c" ] && h=$(docker inspect -f '{{.State.Health.Status}}' "$c")
    if [ "$h" = healthy ]; then
        ok "the chain is healthy"
    else
        bad "the chain is ${h:-not running}"
    fi
    # A restart empties the chain (3.33): when this container started, and
    # how often Docker has restarted it, so one is seen before a demo (D94).
    [ -n "$c" ] && echo "INFO the chain started $(docker inspect -f \
        '{{.State.StartedAt}}, restarted by Docker {{.RestartCount}} times' "$c")"
    got=$(docker port "$c" 2>/dev/null | tr '\n' ' ')
    if [ "$got" = "8545/tcp -> 127.0.0.1:$PET_CHAIN_PORT " ]; then
        ok "published: 8545 on 127.0.0.1 only"
    else
        bad "published: $got"
    fi
    id=$(curl -sS --max-time 20 -H 'content-type: application/json' \
        --data '{"jsonrpc":"2.0","id":1,"method":"eth_chainId","params":[]}' \
        "http://127.0.0.1:$PET_CHAIN_PORT" 2>&1)
    case $id in
        *'"result":"0x7a69"'*) ok "chain ID 31337, from the host" ;;
        *) bad "chain ID: $id" ;;
    esac
    a=none
    if deployed; then
        a=$(pet_ledger exec -T chain node -e \
            'console.log(require(process.env.PET_DEPLOYMENT_FILE).address)')
        ok "PET_Contract's code is at $a"
    else
        bad "PET_Contract is not deployed at the recorded address"
    fi
    # The gateway (B1), over HTTPS from the host, its certificate checked
    # against the demo CA for the bind address; then GW-01.
    g=$(pet_ledger ps -q gateway)
    h=
    [ -n "$g" ] && h=$(docker inspect -f '{{.State.Health.Status}}' "$g")
    if [ "$h" = healthy ]; then
        ok "the gateway is healthy"
    else
        bad "the gateway is ${h:-not running}"
    fi
    got=$(docker port "$g" 2>/dev/null | tr '\n' ' ')
    if [ "$got" = "5443/tcp -> $PET_PUBLISH_ADDR:$PET_GATEWAY_PORT " ]; then
        ok "published: 5443 on $PET_PUBLISH_ADDR only"
    else
        bad "published: $got"
    fi
    records() {
        curl -sS --max-time 20 --cacert "$ca" "$gw/health" 2>&1 |
            sed -n 's/.*"total_records":\([0-9]*\).*/\1/p'
    }
    j=$(curl -sS --max-time 20 --cacert "$ca" "$gw/health" 2>&1)
    if echo "$j" | grep -q '"connected":true' &&
        echo "$j" | grep -q "\"contract_address\":\"$a\""; then
        ok "HTTPS, verified for $PET_BIND_ADDR: /health connected, PET_Contract at $a"
    else
        bad "/health over HTTPS: $j"
    fi
    # The run of the chain (D94): the deploy block's hash, as deploy.js
    # recorded it and as /health reports it to the phone.
    r=$(pet_ledger exec -T chain node -e \
        'console.log(require(process.env.PET_DEPLOYMENT_FILE).deployBlockHash || "")' 2>/dev/null)
    if [ -n "$r" ] && echo "$j" | grep -qi "\"chain_run\":\"$r\""; then
        ok "/health reports this run of the chain, the deploy block's hash $(echo "$r" | cut -c1-14)..."
    else
        bad "the run of the chain: recorded ${r:-none}; /health: $j"
    fi
    a0=$(curl -sS --max-time 20 -H 'content-type: application/json' \
        --data '{"jsonrpc":"2.0","id":1,"method":"eth_accounts","params":[]}' \
        "http://127.0.0.1:$PET_CHAIN_PORT" 2>&1 |
        sed -n 's/.*"result":\["\(0x[0-9a-fA-F]*\)".*/\1/p')
    if [ -n "$a0" ] && echo "$j" | grep -qi "\"account\":\"$a0\""; then
        ok "the gateway writes as the chain's first account, $a0"
    else
        bad "the gateway's account is not the chain's first (${a0:-none})"
    fi
    n0=$(records)
    codes=
    for key in "" "not-a-phone-key-0123456789"; do
        codes="$codes $(curl -sS -o /dev/null -w '%{http_code}' --max-time 20 \
            --cacert "$ca" -H 'content-type: application/json' \
            -H "X-PET-Key: $key" \
            -d '{"fileHash":"0x0000000000000000000000000000000000000000000000000000000000000001"}' \
            "$gw/create-record" 2>&1)"
    done
    n1=$(records)
    if [ "$codes" = " 401 401" ] && [ -n "$n0" ] && [ "$n0" = "$n1" ]; then
        ok "a write with no key or a wrong one: 401, the chain unchanged ($n1 records)"
    else
        bad "writes without a key: HTTP$codes, records ${n0:-?} then ${n1:-?}"
    fi
    e=$(curl -sS --max-time 20 --cacert "$ca" -w ' HTTP %{http_code}' \
        "$gw/get-record?recordId=x" 2>&1)
    case $e in
        *Traceback* | *Werkzeug* | *ebugger* | *"<html"*)
            bad "an error shows a debug page: $e" ;;
        *'"success":false'*' HTTP 500') ok "an error is a plain JSON 500, no debugger page" ;;
        *) bad "an error: $e" ;;
    esac
    dashboard_check
    t=$(docker run --rm --network none --platform "$PET_PLATFORM" "$image" \
        npx hardhat test --no-compile 2>&1)
    last=$(echo "$t" | tail -3 | tr '\n' ' ')
    case $t in
        *failing* | *Error*) bad "the smoke test: $last" ;;
        *" passing"*) ok "the smoke test passes in the image, no network" ;;
        *) bad "the smoke test: $last" ;;
    esac
    m=$(docker exec "$c" uname -m)
    echo "INFO the chain's machine: $m ($PET_PLATFORM)"
    echo "PET ledger check: $pass passed, $fail failed"
    [ "$fail" -eq 0 ]
    ;;
down)
    pet_ledger down
    ;;
switch)
    # D106: see the header. The phone keeps its address, port, certificate
    # and key; only the chain behind the gateway changes.
    to=${1:-}
    case $to in
        hardhat | sepolia) ;;
        *) pet_die "usage: ledger.sh $host switch hardhat|sepolia" ;;
    esac
    if [ "$to" = sepolia ]; then
        sepolia_secrets
        dep=${PET_SEPOLIA_DEPLOYMENT:-$PET_DEPLOY/ledger/sepolia-deployment.json}
        [ -f "$dep" ] ||
            pet_die "no $dep: PET_Contract is not on Sepolia yet (ledger.sh $host deploy-sepolia, at the user's word)"
        pet_ledger stop gateway dashboard
    else
        pet_ledger stop gateway-sepolia dashboard
    fi
    hd=$PET_SECRETS_DIR/hosts
    hf=$hd/$host.env
    mkdir -p "$hd"
    if [ -f "$hf" ]; then
        grep -v '^PET_CHAIN=' "$hf" > "$hf.part" || true
    else
        printf '%s\n' "# This host's chain (D106): written by ledger.sh switch; lib.sh" \
            "# reads it after hosts/$host.env. hardhat or sepolia." > "$hf.part"
    fi
    echo "PET_CHAIN=$to" >> "$hf.part"
    mv "$hf.part" "$hf"
    echo "ok   PET_CHAIN=$to in $hf"
    sh "$PET_DEPLOY/scripts/ledger.sh" "$host" up
    sh "$PET_DEPLOY/scripts/ledger.sh" "$host" check
    ;;
*)
    pet_die "$usage"
    ;;
esac
