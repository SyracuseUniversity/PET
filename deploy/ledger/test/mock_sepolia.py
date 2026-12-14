"""PET (D100; Corrections 3.44): a TEST stand-in for Sepolia's access
points, used only by test-sepolia-mock.sh. Never contacts anything but its
upstream, a Hardhat node the test starts with chain ID 11155111.

It answers HTTPS as eth-sepolia.g.alchemy.com (an Authorization: Bearer
key required, as Alchemy accepts it, and refused otherwise) and as
ethereum-sepolia-rpc.publicnode.com (no key), forwarding JSON-RPC to the
upstream with Sepolia's differences: eth_accounts is empty, eth_send-
Transaction is refused, "finalized" and "safe" are a set number of blocks
behind the latest, and eth_maxPriorityFeePerGas is answered here. Its
control port (plain HTTP, published on the PC's 127.0.0.1 only) lets the
test change the chain ID, the finality lag, the base fee and the tip, cut
the access point off (HTTP 503), read the request log, and send raw
JSON-RPC straight to the upstream (to fund the test key, or to turn
automine off and on).

Usage: mock_sepolia.py <upstream URL> <cert.pem> <key.pem> <access key>
"""
import json
import ssl
import sys
import threading
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

UPSTREAM, CERT, KEY, ACCESS_KEY = sys.argv[1:5]
ALCHEMY = "eth-sepolia.g.alchemy.com"
PUBLICNODE = "ethereum-sepolia-rpc.publicnode.com"
STATE = {"chain_id": None, "lag": 0, "base_fee": None, "tip": 10 ** 9, "outage": False}
LOG = []
LOCK = threading.Lock()


def upstream(payload):
    req = urllib.request.Request(UPSTREAM, data=json.dumps(payload).encode(),
                                 headers={"content-type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)


def one(call):
    m, params, cid = call.get("method"), call.get("params") or [], call.get("id")
    ok = lambda result: {"jsonrpc": "2.0", "id": cid, "result": result}  # noqa: E731
    if m == "eth_chainId" and STATE["chain_id"]:
        return ok(STATE["chain_id"])
    if m == "net_version" and STATE["chain_id"]:
        return ok(str(int(STATE["chain_id"], 16)))
    if m == "eth_accounts":
        return ok([])
    if m == "eth_sendTransaction":
        return {"jsonrpc": "2.0", "id": cid, "error": {"code": -32601, "message": "the method does not exist"}}
    if m == "eth_maxPriorityFeePerGas":
        return ok(hex(STATE["tip"]))
    if m == "eth_getBlockByNumber" and params and params[0] in ("finalized", "safe"):
        latest = int(upstream({"jsonrpc": "2.0", "id": 1, "method": "eth_blockNumber", "params": []})["result"], 16)
        call = dict(call, params=[hex(max(latest - STATE["lag"], 0))] + list(params[1:]))
    out = upstream(call)
    if (m == "eth_getBlockByNumber" and STATE["base_fee"] is not None and params
            and params[0] in ("latest", "pending") and out.get("result")):
        out["result"]["baseFeePerGas"] = hex(STATE["base_fee"])
    return out


class Rpc(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def answer(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_POST(self):
        host = (self.headers.get("Host") or "").split(":")[0]
        auth = self.headers.get("Authorization") or ""
        body = self.rfile.read(int(self.headers.get("content-length") or 0))
        try:
            calls = json.loads(body)
        except ValueError:
            return self.answer(400, {"error": "not JSON"})
        methods = [c.get("method") for c in (calls if isinstance(calls, list) else [calls])]
        with LOCK:
            LOG.append({"host": host, "path": self.path, "auth": bool(auth),
                        "key_in_path": ACCESS_KEY in self.path, "methods": methods})
        if host == ALCHEMY:
            if not self.path.startswith("/v2") or auth != "Bearer " + ACCESS_KEY:
                return self.answer(401, {"error": "unauthorized"})
        elif host != PUBLICNODE:
            return self.answer(421, {"error": "not this host"})
        if STATE["outage"]:
            return self.answer(503, {"error": "unavailable"})
        try:
            out = [one(c) for c in calls] if isinstance(calls, list) else one(calls)
        except Exception as e:  # noqa: BLE001 - the upstream failing is a 502
            return self.answer(502, {"error": str(e)})
        self.answer(200, out)


class Control(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def answer(self, body):
        data = json.dumps(body).encode()
        self.send_response(200)
        self.send_header("content-type", "application/json")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        # keep_blank_values: an empty value resets (chain_id=, base_fee_gwei=)
        q = dict(urllib.parse.parse_qsl(u.query, keep_blank_values=True))
        if u.path == "/set":
            if "chain_id" in q:
                STATE["chain_id"] = q["chain_id"] or None
            if "lag" in q:
                STATE["lag"] = int(q["lag"])
            if "base_fee_gwei" in q:
                STATE["base_fee"] = int(float(q["base_fee_gwei"]) * 1e9) if q["base_fee_gwei"] else None
            if "tip_gwei" in q:
                STATE["tip"] = int(float(q["tip_gwei"]) * 1e9)
            if "outage" in q:
                STATE["outage"] = q["outage"] == "1"
            return self.answer(STATE)
        if u.path == "/log":
            with LOCK:
                return self.answer(LOG)
        if u.path == "/clearlog":
            with LOCK:
                LOG.clear()
            return self.answer([])
        self.answer({"error": "unknown"})

    def do_POST(self):
        if self.path == "/upstream":
            body = self.rfile.read(int(self.headers.get("content-length") or 0))
            return self.answer(upstream(json.loads(body)))
        self.answer({"error": "unknown"})


def main():
    rpc = ThreadingHTTPServer(("0.0.0.0", 443), Rpc)
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(CERT, KEY)
    rpc.socket = ctx.wrap_socket(rpc.socket, server_side=True)
    threading.Thread(target=rpc.serve_forever, daemon=True).start()
    print("mock Sepolia on 443 (as %s and %s), upstream %s" % (ALCHEMY, PUBLICNODE, UPSTREAM), flush=True)
    ThreadingHTTPServer(("0.0.0.0", 8999), Control).serve_forever()


if __name__ == "__main__":
    main()
