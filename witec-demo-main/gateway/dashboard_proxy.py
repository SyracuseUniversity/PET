"""PET (D102; Corrections 3.46): the dashboard for the host's own browser,
read-only, over plain HTTP, so a demonstration shows no certificate
warning and Windows' (or the Mac's) trust store is never touched.

It runs in the gateway image as the compose service "dashboard", published
on the host's 127.0.0.1 only (on the Mac, Colima forwards it to the Mac's
127.0.0.1 only: pet-mac.sh's rule, D87). It forwards GET requests for the
dashboard's own paths, and nothing else, to the gateway's HTTPS API over
the containers' own network, checking the gateway's certificate against
the demo CA; any other path is a 404 and any other method a 405, so no
write can pass through it. It holds no key. The phones' API stays HTTPS
on the gateway's port, unchanged. Standard library only.
"""
import http.client
import json
import os
import ssl
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

UPSTREAM = os.environ.get("PET_DASHBOARD_UPSTREAM", "gateway")
UPSTREAM_PORT = 5443
CA = "/pet/tls/ca.pem"
PORT = 5480  # inside the container; compose publishes it on 127.0.0.1 only
PATHS = ("/dashboard", "/health", "/get-record", "/get-chain-of-custody", "/get-verifications")
PREFIXES = ("/static/vendor/",)

ctx = ssl.create_default_context(cafile=CA)
# The gateway's certificate names the host's own addresses, not the service's
# name on the containers' network: the CA is checked, the name is not (as the
# gateway's own health check does).
ctx.check_hostname = False


class Dashboard(BaseHTTPRequestHandler):
    server_version = "PET-dashboard"
    sys_version = ""

    def log_message(self, fmt, *args):
        print("dashboard: " + fmt % args, flush=True)

    def send(self, code, body, ctype="application/json", extra=()):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        for k, v in extra:
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    def refuse(self, code, why, extra=()):
        self.send(code, json.dumps({"success": False, "error": why}).encode(), extra=extra)

    def do_GET(self):
        path = self.path.split("?", 1)[0]
        if path == "/":
            return self.send(302, b"", "text/plain", (("Location", "/dashboard"),))
        allowed = path in PATHS or (path.startswith(PREFIXES) and ".." not in path)
        if not self.path.startswith("/") or not allowed:
            return self.refuse(404, "not part of the read-only dashboard")
        try:
            conn = http.client.HTTPSConnection(UPSTREAM, UPSTREAM_PORT, context=ctx, timeout=60)
            conn.request("GET", self.path, headers={"Accept": self.headers.get("Accept", "*/*")})
            r = conn.getresponse()
            body = r.read()
            conn.close()
        except (OSError, http.client.HTTPException, ssl.SSLError) as e:
            return self.send(502, json.dumps({"status": "error", "connected": False,
                                              "message": "The dashboard cannot reach the gateway (%s)."
                                              % type(e).__name__}).encode())
        self.send(r.status, body, r.getheader("Content-Type") or "application/octet-stream")

    def no(self):
        self.refuse(405, "read-only: GET only", (("Allow", "GET"),))

    do_POST = do_PUT = do_DELETE = do_PATCH = do_HEAD = do_OPTIONS = no


if __name__ == "__main__":
    print("dashboard: read-only, HTTP on %d, the gateway at https://%s:%d" % (PORT, UPSTREAM, UPSTREAM_PORT),
          flush=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), Dashboard).serve_forever()
