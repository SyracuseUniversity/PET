#!/bin/sh
# PET (D100; Corrections 3.44): Sepolia's minimal version, tested on this PC
# with nothing outside it contacted: the chain image's Hardhat node, run
# with Sepolia's chain ID (hardhat.sepolia-mock.config.js), behind
# mock_sepolia.py, which answers as Alchemy and PublicNode on the test's own
# network; the gateway's container points Sepolia's two names at the mock
# and trusts only the test's throwaway CA (compose.sepolia-mock.yaml). The
# test host is hosts/sepolia-mock.env; its key, phone key, access key and
# certificates are made here, in a temporary folder, and deleted after.
# Run inside WSL, from anywhere: sh deploy/ledger/test/test-sepolia-mock.sh
# The images pet/chain and pet/gateway dev-amd64 must be built (ledger.sh pc
# build). One PASS or FAIL per line; exits 1 if any fails.
set -u
D=$(cd "$(dirname "$0")/../.." && pwd)
L=$D/scripts/ledger.sh
GW_IMG=pet/gateway:dev-amd64
CH_IMG=pet/chain:dev-amd64
NET=pet-sepmock
MOCK_IP=172.31.250.10
PROJ=pet-ledger-sepmock
pass=0
fail=0
ok() { echo "PASS $*"; pass=$((pass + 1)); }
bad() { echo "FAIL $*"; fail=$((fail + 1)); }
T=$(mktemp -d /tmp/pet-sepmock.XXXXXX)
export PET_TEST_DIR="$T" PET_SECRETS_DIR="$T/secrets"

cleanup() {
    sh "$L" sepolia-mock down >/dev/null 2>&1
    docker rm -f pet-sepmock-chain pet-sepmock-mock >/dev/null 2>&1
    for v in sepolia-state gateway-tls chain-state; do docker volume rm "${PROJ}_$v" >/dev/null 2>&1; done
    docker network rm "$NET" >/dev/null 2>&1
    rm -rf "$T"
}
trap cleanup EXIT
for i in "$GW_IMG" "$CH_IMG"; do
    docker image inspect "$i" >/dev/null 2>&1 || { echo "FAIL no image $i: ledger.sh pc build first"; exit 1; }
done

# 1. A throwaway CA, the gateway's certificate and the mock's (Sepolia's
# two access point names), the test key, the access key and a phone key.
mkdir -p "$T/ca" "$T/mock" "$T/secrets/ca" "$T/secrets/tls/sepolia-mock"
q() { "$@" >/dev/null 2>&1 || { echo "FAIL $*"; exit 1; }; }
# Python 3.14 checks strictly (RFC 5280): the CA marked as one, with its key
# usage, and each certificate with key identifiers.
q openssl req -x509 -newkey rsa:2048 -nodes -keyout "$T/ca/ca.key" -out "$T/ca/ca.pem" -days 2 \
    -subj "/CN=PET sepolia-mock test CA" -addext "basicConstraints=critical,CA:TRUE" \
    -addext "keyUsage=critical,keyCertSign,cRLSign" -addext "subjectKeyIdentifier=hash"
cp "$T/ca/ca.pem" "$T/secrets/ca/ca.pem"
cert() { # out-dir key-name cert-name CN SAN
    q openssl req -newkey rsa:2048 -nodes -keyout "$1/$2" -out "$T/req.csr" -subj "/CN=$4"
    printf 'subjectAltName=%s\nbasicConstraints=CA:FALSE\nkeyUsage=digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\nsubjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid,issuer\n' "$5" > "$T/ext.cnf"
    q openssl x509 -req -in "$T/req.csr" -CA "$T/ca/ca.pem" -CAkey "$T/ca/ca.key" -CAcreateserial \
        -out "$1/$3" -days 2 -extfile "$T/ext.cnf"
}
cert "$T/secrets/tls/sepolia-mock" server.key server.pem 127.0.0.1 "IP:127.0.0.1,DNS:localhost"
cert "$T/mock" key.pem cert.pem eth-sepolia.g.alchemy.com \
    "DNS:eth-sepolia.g.alchemy.com,DNS:ethereum-sepolia-rpc.publicnode.com"
chmod 644 "$T/mock/key.pem"
rnd() { LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c "$1"; }
RPCKEY=k$(rnd 31)
PHONEKEY=phone1:$(rnd 24)
kp=$(docker run --rm --network none --entrypoint python "$GW_IMG" -c \
    'from eth_account import Account; a = Account.create(); print(a.address, a.key.hex())')
ACCT=${kp% *}
PK=${kp#* }
export PET_SEPOLIA_ACCOUNT="$ACCT"
(umask 077 && printf 'PET_TAK_DB_PASSWORD=%s\nPET_TAK_DB_ADMIN_PASSWORD=%s\nPET_GATEWAY_PHONE_KEYS=%s\nPET_SEPOLIA_RPC_KEY=%s\nPET_SEPOLIA_PRIVATE_KEY=%s\n' \
    "$(rnd 20)" "$(rnd 20)" "$PHONEKEY" "$RPCKEY" "$PK" > "$T/secrets/secrets.env")
ok "a throwaway CA, certificates, key ($ACCT), access key and phone key, in $T"

# 2. The test network, the Hardhat node as Sepolia (11155111), the mock.
q docker network create --subnet 172.31.250.0/24 "$NET"
q docker run -d --name pet-sepmock-chain --network "$NET" \
    -v "$D/ledger/test/hardhat.sepolia-mock.config.js:/app/hardhat.sepolia-mock.config.js:ro" \
    "$CH_IMG" npx hardhat --config hardhat.sepolia-mock.config.js node --hostname 0.0.0.0 --port 8545
q docker run -d --name pet-sepmock-mock --network "$NET" --ip "$MOCK_IP" --user 0 \
    -p 127.0.0.1:18999:8999 -v "$D/ledger/test/mock_sepolia.py:/test/mock_sepolia.py:ro" \
    -v "$T/mock:/test/mock:ro" --entrypoint python "$GW_IMG" \
    /test/mock_sepolia.py http://pet-sepmock-chain:8545 /test/mock/cert.pem /test/mock/key.pem "$RPCKEY"
up() { curl -sS --max-time 30 -H 'content-type: application/json' -d "$1" http://127.0.0.1:18999/upstream; }
ctl() { curl -sS --max-time 10 "http://127.0.0.1:18999/$1" >/dev/null; }
i=0
until up '{"jsonrpc":"2.0","id":1,"method":"eth_chainId","params":[]}' 2>/dev/null | grep -q '"0xaa36a7"'; do
    i=$((i + 1)); [ $i -le 60 ] || { bad "the Hardhat node as Sepolia did not start"; exit 1; }; sleep 2
done
ok "the Hardhat node answers chain ID 11155111 behind the mock"
accts=$(up '{"jsonrpc":"2.0","id":1,"method":"eth_accounts","params":[]}' |
    sed -n 's/.*"result": *\[\(.*\)\].*/\1/p' | tr -d '" ')
if docker run --rm --network none -e ACCTS="$accts" --entrypoint python "$GW_IMG" -c \
    'import os, sepolia; got = {a.lower() for a in os.environ["ACCTS"].split(",")}; raise SystemExit(0 if got == sepolia.HARDHAT_ACCOUNTS and len(got) == 20 else 1)'; then
    ok "sepolia.HARDHAT_ACCOUNTS is exactly a Hardhat node's twenty accounts"
else
    bad "sepolia.HARDHAT_ACCOUNTS differs from the node's accounts: $accts"
fi
a0=${accts%%,*}
up "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"eth_sendTransaction\",\"params\":[{\"from\":\"$a0\",\"to\":\"$ACCT\",\"value\":\"0x8ac7230489e80000\"}]}" >/dev/null
b=$(up "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"eth_getBalance\",\"params\":[\"$ACCT\",\"latest\"]}")
case $b in
    *'"0x8ac7230489e80000"'*) ok "the test key funded from Hardhat's account #0, on the upstream (10 ETH)" ;;
    *) bad "funding the test key: $b"; exit 1 ;;
esac
if docker run --rm --network none -e PET_SEPOLIA_RPC=alchemy -e PET_SEPOLIA_RPC_KEY=k0123456789abcdefXYZ \
    -e PET_SEPOLIA_ACCOUNT="$ACCT" -e PET_SEPOLIA_MAX_FEE_GWEI=30 -e PET_SEPOLIA_MIN_BALANCE=0.02 \
    --entrypoint python "$GW_IMG" -c \
    'import sepolia; t = sepolia.Settings().redact("HTTPError for https://x/v2/k0123456789abcdefXYZ"); raise SystemExit(0 if "k0123" not in t and "<key>" in t else 1)'; then
    ok "an error text never carries the access point's key (redact)"
else
    bad "redact left the key in an error text"
fi

# 3. Deploy once (ledger.sh deploy-sepolia), then a second time refused.
out=$(sh "$L" sepolia-mock deploy-sepolia 2>&1)
rec=$T/sepolia-deployment.json
if [ -f "$rec" ] && grep -q '"chainId": 11155111' "$rec" && grep -qi "\"deployer\": \"$ACCT\"" "$rec" &&
    grep -q '"codeHash": "0x' "$rec"; then
    ok "deploy-sepolia: PET_Contract deployed, final, the record written ($(sed -n 's/.*"address": "\(0x[0-9a-fA-F]*\)".*/\1/p' "$rec"))"
else
    bad "deploy-sepolia: $out"
fi
out=$(sh "$L" sepolia-mock deploy-sepolia 2>&1)
case $out in *"deployed to Sepolia once only"*) ok "deploy-sepolia refuses a second deploy" ;; *) bad "a second deploy: $out" ;; esac

# 4. Up and check, through ledger.sh.
out=$(sh "$L" sepolia-mock up 2>&1)
case $out in *"the Sepolia gateway is up"*) ok "ledger.sh up: the Sepolia gateway healthy" ;; *) bad "up: $out"; exit 1 ;; esac
out=$(sh "$L" sepolia-mock check 2>&1)
case $out in
    *", 0 failed"*) ok "ledger.sh check (Sepolia): $(echo "$out" | grep -c '^PASS') PASS, 0 FAIL" ;;
    *) bad "check: $(echo "$out" | grep -v '^PASS')" ;;
esac
dh=$(curl -sS --max-time 30 http://127.0.0.1:15480/health)
case $dh in
    *'"chain_id":11155111'*'"explorer_url":"https://sepolia.etherscan.io"'*) ok "the read-only dashboard (HTTP, 127.0.0.1) reaches Sepolia's gateway (D102)" ;;
    *) bad "the dashboard on Sepolia: $dh" ;;
esac

# 5. Writes, as the phone makes them.
GW=https://127.0.0.1:15443
w() {
    curl -sS --max-time 45 --cacert "$T/ca/ca.pem" -H 'content-type: application/json' \
        -H "X-PET-Key: ${PHONEKEY#phone1:}" -d "{\"fileHash\":\"$1\"}" \
        -w ' HTTP %{http_code} %{time_total}' "$GW/create-record"
}
health() { curl -sS --max-time 45 --cacert "$T/ca/ca.pem" -w ' HTTP %{http_code}' "$GW/health"; }
H1=0x$(printf '1%.0s' $(seq 64))
H2=0x$(printf '2%.0s' $(seq 64))
H3=0x$(printf '3%.0s' $(seq 64))
H4=0x$(printf '4%.0s' $(seq 64))
run=$(sed -n 's/.*"deployBlockHash": "\(0x[0-9a-f]*\)".*/\1/p' "$rec")
ctl clearlog
r=$(w "$H1")
case $r in
    *"\"chain_run\":\"$run\""*'"record_id":1'*' HTTP 200 '*) ok "a write: HTTP 200, record 1, this run" ;;
    *) bad "a write: $r" ;;
esac
log=$(curl -sS http://127.0.0.1:18999/log)
n=$(echo "$log" | grep -o '"host": "eth-sepolia.g.alchemy.com"' | wc -l)
if [ "$n" -gt 0 ] && ! echo "$log" | grep -q '"auth": false' && ! echo "$log" | grep -q '"key_in_path": true' &&
    ! echo "$log" | grep -q 'publicnode'; then
    ok "the gateway asked only the named access point ($n requests), its key in a header, never in the URL"
else
    bad "the access point's requests: $log"
fi
up '{"jsonrpc":"2.0","id":1,"method":"evm_setAutomine","params":[false]}' >/dev/null
r=$(w "$H2")
t=${r##* }
case $r in
    *'"error":"pending"'*'"transaction_hash":"0x'*' HTTP 500 '*)
        if awk -v t="$t" 'BEGIN { exit !(t >= 19 && t < 29) }'; then
            ok "no block for 20 s: HTTP 500 pending, with the transaction, after ${t} s (under the phone's 30 s)"
        else
            bad "pending answered after $t s"
        fi ;;
    *) bad "a write with no block: $r" ;;
esac
up '{"jsonrpc":"2.0","id":1,"method":"evm_mine","params":[]}' >/dev/null
up '{"jsonrpc":"2.0","id":1,"method":"evm_setAutomine","params":[true]}' >/dev/null
g2=$(curl -sS --max-time 30 --cacert "$T/ca/ca.pem" "$GW/get-record?recordId=2")
case $g2 in *"\"fileHash\":\"$(echo "$H2" | cut -c3-)\""*) ok "once mined, the pending write is record 2 (the phone's check finds it)" ;; *) bad "record 2: $g2" ;; esac
ctl "set?base_fee_gwei=100"
r=$(w "$H3")
case $r in *'"error":"refused"'*'ceiling'*' HTTP 409 '*) ok "the fee above the 30 gwei ceiling: HTTP 409, refused before signing" ;; *) bad "a write over the ceiling: $r" ;; esac
ctl "set?base_fee_gwei="
ctl "set?outage=1"
h=$(health)
case $h in
    *'"status":"rpc_unreachable"'*' HTTP 503') ok "the access point cut off: /health 503 rpc_unreachable, not chain_restarted" ;;
    *) bad "/health with the access point cut off: $h" ;;
esac
r=$(w "$H4")
case $r in *'"error":"rpc_unreachable"'*' HTTP 409 '*) ok "a write with the access point cut off: HTTP 409, not sent" ;; *) bad "a write cut off: $r" ;; esac
ctl "set?outage=0"
h=$(health)
case $h in *'"total_records":2'*' HTTP 200') ok "back: /health 200, 2 records (nothing written while refused)" ;; *) bad "/health back: $h" ;; esac
r=$(w "$H4")
case $r in *'"record_id":3'*' HTTP 200 '*) ok "a write after the pending one and the refusals: record 3 (the nonce kept)" ;; *) bad "the next write: $r" ;; esac
gwc=$(docker ps -q --filter "name=${PROJ}-gateway-sepolia")
if [ -n "$gwc" ] && ! docker logs "$gwc" 2>&1 | grep -q "$RPCKEY"; then
    ok "the gateway's log never shows the access point's key"
else
    bad "the gateway's log shows the access point's key, or no gateway"
fi

# 6. The guard, one refusal at a time: server.py imported in a one-off
# container like the service (the mock's names, the test CA, the state).
g() {
    docker run --rm --network "$NET" --add-host "eth-sepolia.g.alchemy.com:$MOCK_IP" \
        --add-host "ethereum-sepolia-rpc.publicnode.com:$MOCK_IP" --dns 127.0.0.1 \
        -v "${PROJ}_sepolia-state:/pet/state:ro" -v "$T/ca/ca.pem:/test/ca.pem:ro" -v "$T/bad:/bad:ro" \
        -e REQUESTS_CA_BUNDLE=/test/ca.pem -e PET_CHAIN=sepolia -e PET_CHAIN_NAME=Sepolia \
        -e PET_STATE_DIR="${STATE:-/pet/state}" -e PET_GATEWAY_PHONE_KEYS="$PHONEKEY" \
        -e PET_SEPOLIA_RPC="${RPC-alchemy}" -e PET_SEPOLIA_RPC_KEY="${RKEY-$RPCKEY}" \
        -e PET_SEPOLIA_ACCOUNT="${AC-$ACCT}" -e PET_SEPOLIA_MAX_FEE_GWEI=30 \
        -e PET_SEPOLIA_MIN_BALANCE="${MIN-0.02}" -e PET_EXPLORER_URL=https://sepolia.etherscan.io \
        -e PRIVATE_KEY="${KEY-$PK}" --entrypoint python "$GW_IMG" -c 'import server' 2>&1
}
guard() { # what pattern ; the caller sets the variables g reads
    o=$(g)
    rc=$?
    case $pat in
        OK) if [ $rc -eq 0 ]; then ok "the guard passes: $1"; else bad "$1: $o"; fi ;;
        *) case $o in *"$pat"*": refusing to start"*) ok "the guard refuses $1" ;; *) bad "$1 (rc $rc): $o" ;; esac ;;
    esac
}
mkdir -p "$T/bad"
cid=$(docker create "$CH_IMG")
docker cp "$cid:/app/artifacts/contracts/PET_Contract.sol/PET_Contract.json" "$T/bad/PET_Contract.json" >/dev/null 2>&1
docker rm "$cid" >/dev/null
sed "s/\"address\": \"0x[0-9a-fA-F]*\"/\"address\": \"$ACCT\"/" "$rec" > "$T/bad/deployment.json"
# Each case sets what g reads, then unsets it (a variable set in front of
# a shell function call may outlive the call in POSIX sh).
pat=OK; guard "the test's own settings (Alchemy)"
RPC=publicnode; pat=OK; guard "PublicNode, switched in the settings"; unset RPC
RPC=infura; pat="not one of"; guard "an access point not in its table"; unset RPC
RKEY=; pat="no access point key"; guard "Alchemy with no key"; unset RKEY
RKEY=wrongwrongwrong0123456789; pat="did not answer"; guard "a wrong access point key (the mock's 401)"
case $o in *wrongwrong*) bad "that refusal shows the wrong key: $o" ;; *) ok "that refusal does not show the key" ;; esac
unset RKEY
AC=0x000000000000000000000000000000000000dEaD; pat="is not PET_SEPOLIA_ACCOUNT"
guard "a key whose account is not the settings'"; unset AC
KEY=0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d
AC=0x70997970C51812dc3A010C7d01b50e0d17dc79C8; pat="Hardhat's published test accounts"
guard "Hardhat's account #1"; unset KEY AC
MIN=100000; pat="below the minimum"; guard "a balance below the minimum"; unset MIN
STATE=/bad; pat="is not PET_Contract's"; guard "no PET_Contract code at the recorded address"; unset STATE
ctl "set?chain_id=0x1"
pat="answers chain ID 1,"; guard "an access point answering chain 1"
ctl "set?chain_id="
ctl "set?lag=100000"
pat="is not final yet"; guard "a deploy block not yet final"
ctl "set?lag=0"
ctl "set?outage=1"
pat="did not answer"; guard "an access point that does not answer at the start"
ctl "set?outage=0"

echo "PET Sepolia mock test: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
