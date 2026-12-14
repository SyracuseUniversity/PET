"""PET (D89; D103, a): make_mac_usb.py against a made-up PET_demo_secrets in a
temporary folder (its own throwaway CA, from openssl; dummy stores and a
dummy package), with stand-ins for what it asks of Windows, so that a
temporary folder stands for the drive. Nothing real is read or written.
One PASS or FAIL per line; exits 1 if any fails.
Run with this PC's Python (Windows), python -I, openssl on PATH (Git's).
"""
import contextlib
import hashlib
import io
import os
import shutil
import subprocess
import sys
import tempfile
import zipfile

sys.dont_write_bytecode = True  # no __pycache__ beside the script
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_mac_usb as m  # noqa: E402

passed = failed = 0
PASSPHRASE = "pp0123456789abcdefPASSPHRASE0123"
PHONE1_KEY = "k1" * 10
BS_KEY = "kb" * 10


def ok(what):
    global passed
    passed += 1
    print(f"PASS {what}")


def bad(what):
    global failed
    failed += 1
    print(f"FAIL {what}")


def check(cond, what):
    ok(what) if cond else bad(what)


def ssl_(*args, cwd):
    subprocess.run(["openssl", *args], cwd=cwd, check=True, capture_output=True)


def secrets_folder(top, addr, client="bluestacks1"):
    """A PET_demo_secrets as this PC's scripts leave it, for the Mac at addr,
    with the ATAK client named (BlueStacks Air's, or from D103 phone2)."""
    s = os.path.join(top, "PET_demo_secrets")
    for d in ("hosts", "ca", "tls/mac", "tak/mac/files", "tak/mac/phones", "packages/mac", "tls/pc"):
        os.makedirs(os.path.join(s, d))
    ca = os.path.join(s, "ca")
    ssl_("req", "-x509", "-newkey", "rsa:2048", "-keyout", "ca.key", "-passout", "pass:" + PASSPHRASE,
         "-subj", "/CN=test demo CA", "-days", "2", "-addext", "basicConstraints=critical,CA:TRUE",
         "-out", "ca.pem", cwd=ca)
    tls = os.path.join(s, "tls", "mac")
    with open(os.path.join(tls, "ext.cnf"), "w") as f:
        f.write(f"subjectAltName=IP:{addr}\n")
    ssl_("req", "-newkey", "rsa:2048", "-nodes", "-keyout", "server.key", "-subj", "/CN=mac",
         "-out", "server.csr", cwd=tls)
    ssl_("x509", "-req", "-in", "server.csr", "-CA", "../../ca/ca.pem", "-CAkey", "../../ca/ca.key",
         "-passin", "pass:" + PASSPHRASE, "-set_serial", "7", "-days", "2", "-extfile", "ext.cnf",
         "-out", "server.pem", cwd=tls)
    for f in ("ext.cnf", "server.csr"):
        os.remove(os.path.join(tls, f))
    with open(os.path.join(s, "hosts", "mac.env"), "w", newline="\n") as f:
        f.write(f"PET_BIND_ADDR={addr}\nPET_CERT_IPS={addr}\n")
    with open(os.path.join(s, "secrets.env"), "w", newline="\n") as f:
        f.write(f"PET_TAK_DB_PASSWORD=pcdb0123456789\nPET_TAK_DB_ADMIN_PASSWORD=pcadmin0123456789\n"
                f"PET_GATEWAY_PHONE_KEYS=phone1:{PHONE1_KEY},{client}:{BS_KEY}\n"
                f"PET_CA_KEY_PASSPHRASE={PASSPHRASE}\nPET_TAK_PHONE_P12_PASSWORD=p12pass0123\n")
    files = os.path.join(s, "tak", "mac", "files")
    shutil.copy(os.path.join(ca, "ca.pem"), os.path.join(files, "ca.pem"))
    for f in (f"{addr}.jks", "truststore-root.jks", "fed-truststore.jks", "admin.pem", "admin.p12",
              "phone1.pem", f"{client}.pem"):
        with open(os.path.join(files, f), "wb") as o:
            o.write(f"stand-in {f}".encode())
    phones = os.path.join(s, "tak", "mac", "phones")
    for p in ("phone1", client):
        for x in (".pem", ".key", ".p12", "-legacy.p12"):
            with open(os.path.join(phones, p + x), "wb") as o:
                o.write(f"stand-in {p}{x}".encode())
    for x in ("truststore-demo-ca.p12", "truststore-demo-ca-legacy.p12"):
        with open(os.path.join(phones, x), "wb") as o:
            o.write(b"stand-in")
    with zipfile.ZipFile(os.path.join(s, "packages", "mac", f"PET-mac-{client}.zip"), "w") as z:
        z.writestr("MANIFEST/manifest.xml", "<MissionPackageManifest/>")
        z.writestr("certs/pet-mac.pref", f"<preferences><entry key=\"connectString0\">{addr}:8089:ssl</entry>"
                   f"<entry key=\"pet_gateway_address\">https://{addr}:5443</entry></preferences>")
        z.writestr(f"certs/{client}.p12", "stand-in")
    return s


class FakeWindows(m.Windows):
    def __init__(self, drives, kind=2, bus="", roots=()):
        self.drives, self.kind, self.bus, self.roots = drives, kind, bus, list(roots)

    def drive_type(self, root):
        return self.kind

    def bus_type(self, letter):
        return self.bus

    def system_drive(self):
        return "C:"

    def root(self, letter):
        return self.drives

    def sync_roots(self):
        return self.roots


def run(fn, *args):
    out = io.StringIO()
    try:
        with contextlib.redirect_stdout(out):
            r = fn(*args)
        return "ok", out.getvalue(), r
    except m.Refused as e:
        return "refused", str(e), None


def refused(what, needle, fn, *args):
    r, text, _ = run(fn, *args)
    check(r == "refused" and needle in text, f"{what}: refused ({text[:110]})")


def tree(d):
    return sorted(os.path.relpath(os.path.join(a, n), d).replace("\\", "/") for a, _, ns in os.walk(d) for n in ns)


def main():
    top = tempfile.mkdtemp()
    try:
        tests(top)
    finally:
        shutil.rmtree(top, ignore_errors=True)
    print(f"PET make_mac_usb tests: {passed} passed, {failed} failed")
    sys.exit(1 if failed else 0)


def tests(top):
    addr = "10.20.30.40"
    s = secrets_folder(os.path.join(top, "a"), addr)
    usb = os.path.join(top, "usb")
    os.makedirs(usb)
    win = FakeWindows(usb)
    target = os.path.join(usb, m.OUT)
    pc_before = open(os.path.join(s, "secrets.env"), "rb").read()

    r, text, _ = run(m.make, s, "E:", ["phone1"], "bluestacks1", True, win)
    check(r == "ok" and "--dry-run: nothing written" in text and not os.path.exists(target),
          "--dry-run: everything checked, nothing written to the drive")
    check(open(os.path.join(s, "secrets.env"), "rb").read() == pc_before,
          "--dry-run: this PC's secrets file unchanged")

    r, text, _ = run(m.make, s, "E:", ["phone1"], "bluestacks1", False, win)
    want = sorted(["SHA256SUMS", "hosts/mac.env", "secrets.env", "ca/ca.pem", "tls/mac/server.pem",
                   "tls/mac/server.key", f"tak/mac/files/{addr}.jks", "tak/mac/files/truststore-root.jks",
                   "tak/mac/files/fed-truststore.jks", "tak/mac/files/ca.pem", "tak/mac/files/admin.pem",
                   "tak/mac/files/admin.p12", "tak/mac/files/phone1.pem", "tak/mac/files/bluestacks1.pem",
                   "tak/mac/phones/phone1.pem", "tak/mac/phones/bluestacks1.pem",
                   "packages/PET-mac-bluestacks1.zip"])
    check(r == "ok" and tree(target) == want, f"write: exactly D89's list, {len(want) - 1} files and the manifest")
    if r != "ok":
        print(text)
        return
    lines = open(os.path.join(target, "SHA256SUMS"), "rb").read()
    good = all(hashlib.sha256(open(os.path.join(target, *rel.split("/")), "rb").read()).hexdigest() == h
               for h, rel in (l.split("  ", 1) for l in lines.decode().splitlines()))
    check(b"\r" not in lines and good and len(lines.splitlines()) == len(want) - 1,
          "write: the manifest, LF lines as shasum -c reads them, each SHA-256 right")
    pc_after = open(os.path.join(s, "secrets.env")).read()
    usb_env = open(os.path.join(target, "secrets.env")).read()
    kept = dict(l.split("=", 1) for l in pc_after.splitlines())
    check(pc_after.startswith(pc_before.decode()) and kept.get("PET_MAC_TAK_DB_PASSWORD")
          and kept.get("PET_MAC_TAK_DB_ADMIN_PASSWORD"),
          "write: the Mac's database passwords made once and kept in this PC's secrets file (D89, a)")
    check(usb_env == f"PET_TAK_DB_PASSWORD={kept['PET_MAC_TAK_DB_PASSWORD']}\n"
          f"PET_TAK_DB_ADMIN_PASSWORD={kept['PET_MAC_TAK_DB_ADMIN_PASSWORD']}\n"
          f"PET_GATEWAY_PHONE_KEYS=phone1:{PHONE1_KEY}\n",
          "write: the Mac's secrets.env, its database passwords and phone1's gateway key only")
    everything = b"".join(open(os.path.join(target, *r.split("/")), "rb").read() for r in want)
    key = open(os.path.join(s, "ca", "ca.key"), "rb").read()
    check(PASSPHRASE.encode() not in everything and key not in everything and b"pcdb0123456789" not in everything
          and BS_KEY.encode() not in everything,
          "write: no CA key or passphrase, nor this PC's own database passwords, nor an unnamed phone's key")
    check(not any(r.endswith((".key", ".p12")) and r.startswith("tak/mac/phones/") for r in want),
          "write: no phone's private key or .p12 (D89, c)")

    refused("a second write while the first copy is there", "exists: delete the last copy first",
            m.make, s, "E:", ["phone1"], "bluestacks1", False, win)
    shutil.copytree(target, os.path.join(top, "first-copy"))
    r, text, code = run(m.delete, "E:", win)
    check(r == "ok" and code == 0 and not os.path.exists(target), f"--delete: {text.strip()[:90]}")
    r, text, _ = run(m.make, s, "E:", ["phone1"], "bluestacks1", False, win)
    again = open(os.path.join(target, "secrets.env")).read()
    check(r == "ok" and again == usb_env, "write again: the same database passwords as the first (kept once)")
    with open(os.path.join(target, "notes.txt"), "w") as f:
        f.write("not ours")
    r, text, code = run(m.delete, "E:", win)
    check(r == "ok" and code == 1 and tree(target) == ["notes.txt"],
          "--delete: a file not on the list is left in place, and named")
    shutil.rmtree(target)

    # D89, 3: the drive.
    refused("the system drive", "is the system drive", m.make, s, "C:", ["phone1"], "bluestacks1", True, win)
    refused("a fixed disk not on the USB bus", "not a removable drive", m.make, s, "E:", ["phone1"],
            "bluestacks1", True, FakeWindows(usb, kind=3, bus="NVMe"))
    refused("a network drive", "not a removable drive", m.make, s, "E:", ["phone1"], "bluestacks1", True,
            FakeWindows(usb, kind=4))
    refused("Google Drive's G: (a virtual disk, no bus)", "not a removable drive", m.make, s, "G:", ["phone1"],
            "bluestacks1", True, FakeWindows(usb, kind=3, bus=""))
    refused("a drive a sync service keeps a folder on", "holds a folder a sync service keeps",
            m.make, s, "E:", ["phone1"], "bluestacks1", True, FakeWindows(usb, roots=["E:\\Backups"]))
    r, _, _ = run(m.make, s, "E:", ["phone1"], "bluestacks1", True, FakeWindows(usb, kind=3, bus="USB"))
    check(r == "ok", "a disk on the USB bus that Windows calls fixed: accepted")
    refused("--delete on the system drive", "is the system drive", m.delete, "C:", win)

    # D89, 1 and 2: the address, the list, the CA's key and passphrase.
    doc = secrets_folder(os.path.join(top, "b"), "192.0.2.10")
    r, _, _ = run(m.make, doc, "E:", ["phone1"], "bluestacks1", True, win)
    check(r == "ok", "a documentation address: allowed with --dry-run")
    refused("a documentation address, written", "documentation address", m.make, doc, "E:", ["phone1"],
            "bluestacks1", False, win)

    def variant(name, change):
        d = os.path.join(top, name)
        shutil.copytree(s, d)
        change(d)
        return d

    def put(d, rel, data, mode="wb"):
        with open(os.path.join(d, *rel.split("/")), mode) as f:
            f.write(data)

    refused("no address yet", "the Mac's address is not known yet", m.make,
            variant("c", lambda d: os.remove(os.path.join(d, "hosts", "mac.env"))), "E:", ["phone1"],
            "bluestacks1", True, win)
    refused("hosts/mac.env setting another name", "may set only", m.make,
            variant("d", lambda d: put(d, "hosts/mac.env", b"PET_SECRETS_DIR=/tmp\n", "ab")), "E:", ["phone1"],
            "bluestacks1", True, win)
    refused("hosts/mac.env with Windows line ends", "Windows line ends", m.make,
            variant("e", lambda d: put(d, "hosts/mac.env", f"PET_BIND_ADDR={addr}\r\nPET_CERT_IPS={addr}\r\n".encode())),
            "E:", ["phone1"], "bluestacks1", True, win)
    refused("a file in tak/mac/files not on the list", "not exactly TAK's stores", m.make,
            variant("f", lambda d: shutil.copy(os.path.join(d, "ca", "ca.key"), os.path.join(d, "tak", "mac", "files"))),
            "E:", ["phone1"], "bluestacks1", True, win)
    refused("a store missing from tak/mac/files", "not exactly TAK's stores", m.make,
            variant("g", lambda d: os.remove(os.path.join(d, "tak", "mac", "files", "fed-truststore.jks"))),
            "E:", ["phone1"], "bluestacks1", True, win)
    refused("the CA's key inside a file of the set", "holds the demo CA's key or its passphrase", m.make,
            variant("h", lambda d: shutil.copy(os.path.join(d, "ca", "ca.key"), os.path.join(d, "tak", "mac", "files", "admin.p12"))),
            "E:", ["phone1"], "bluestacks1", True, win)

    def pkg_with_passphrase(d):
        p = os.path.join(d, "packages", "mac", "PET-mac-bluestacks1.zip")
        with zipfile.ZipFile(p, "a") as z:
            z.writestr("certs/notes.txt", f"passphrase {PASSPHRASE}")
    refused("the CA's passphrase inside the package", "holds the demo CA's key or its passphrase", m.make,
            variant("i", pkg_with_passphrase), "E:", ["phone1"], "bluestacks1", True, win)
    refused("a server certificate for another address", "does not name", m.make,
            variant("j", lambda d: put(d, "hosts/mac.env", b"PET_BIND_ADDR=10.20.30.41\nPET_CERT_IPS=10.20.30.41\n")),
            "E:", ["phone1"], "bluestacks1", True, win)
    refused("a phone with no gateway key", "no gateway key for phone9", m.make, s, "E:", ["phone9"],
            "bluestacks1", True, win)
    refused("BlueStacks Air with no TAK certificate", "no TAK certificate for bluestacks2", m.make, s, "E:",
            ["phone1"], "bluestacks2", True, win)
    refused("no connection package for BlueStacks Air", "run make-connection-package.sh mac bluestacks1", m.make,
            variant("k", lambda d: os.remove(os.path.join(d, "packages", "mac", "PET-mac-bluestacks1.zip"))),
            "E:", ["phone1"], "bluestacks1", True, win)
    refused("no server key", "run issue-server-cert.sh mac", m.make,
            variant("l", lambda d: os.remove(os.path.join(d, "tls", "mac", "server.key"))),
            "E:", ["phone1"], "bluestacks1", True, win)

    # D103, a: the phone on a USB cable, the Mac's address 127.0.0.1, only
    # with --usb-link; Dominick's phone, phone2, the client.
    lo = secrets_folder(os.path.join(top, "lo"), "127.0.0.1", "phone2")
    refused("127.0.0.1 without --usb-link", "loopback address: for the phone on a USB cable, --usb-link",
            m.make, lo, "E:", ["phone2"], "phone2", True, win)
    refused("--usb-link with an address on a network", "--usb-link: PET_BIND_ADDR must be 127.0.0.1",
            m.make, s, "E:", ["phone1"], "bluestacks1", True, win, True)
    two = os.path.join(top, "lo-2")
    shutil.copytree(lo, two)
    with open(os.path.join(two, "hosts", "mac.env"), "w", newline="\n") as f:
        f.write("PET_BIND_ADDR=127.0.0.2\nPET_CERT_IPS=127.0.0.2\n")
    refused("--usb-link with 127.0.0.2", "--usb-link: PET_BIND_ADDR must be 127.0.0.1",
            m.make, two, "E:", ["phone2"], "phone2", True, win, True)
    r, text, _ = run(m.make, lo, "E:", ["phone2"], "phone2", False, win, True)
    want = sorted(["SHA256SUMS", "hosts/mac.env", "secrets.env", "ca/ca.pem", "tls/mac/server.pem",
                   "tls/mac/server.key", "tak/mac/files/127.0.0.1.jks", "tak/mac/files/truststore-root.jks",
                   "tak/mac/files/fed-truststore.jks", "tak/mac/files/ca.pem", "tak/mac/files/admin.pem",
                   "tak/mac/files/admin.p12", "tak/mac/files/phone1.pem", "tak/mac/files/phone2.pem",
                   "tak/mac/phones/phone1.pem", "tak/mac/phones/phone2.pem", "packages/PET-mac-phone2.zip"])
    check(r == "ok" and "the set for the Mac at 127.0.0.1" in text and tree(target) == want,
          f"--usb-link: the set for 127.0.0.1 with phone2's package, {len(want) - 1} files and the manifest")
    if r == "ok":
        usb_env = open(os.path.join(target, "secrets.env")).read()
        check(usb_env.endswith(f"PET_GATEWAY_PHONE_KEYS=phone2:{BS_KEY}\n") and PHONE1_KEY not in usb_env,
              "--usb-link: the Mac's secrets.env holds phone2's gateway key alone")
        run(m.delete, "E:", win)
    else:
        print(text)

    # D105, 3: Dominick's set, --usb-link --no-package: his phone's package
    # is imported from this PC, so the stick carries none (D86), and the
    # package need not even exist here for the stick to be made.
    r, text, _ = run(m.make, lo, "E:", ["phone2"], "phone2", False, win, True, True)
    nopkg = [w for w in want if not w.startswith("packages/")]
    check(r == "ok" and tree(target) == nopkg and not os.path.exists(os.path.join(target, "packages")),
          f"--usb-link --no-package: Dominick's set, {len(nopkg) - 1} files and the manifest, no package")
    if r == "ok":
        run(m.delete, "E:", win)
    else:
        print(text)
    gone = os.path.join(top, "lo-nopkg")
    shutil.copytree(lo, gone)
    os.remove(os.path.join(gone, "packages", "mac", "PET-mac-phone2.zip"))
    r, _, _ = run(m.make, gone, "E:", ["phone2"], "phone2", True, win, True, True)
    check(r == "ok", "--no-package: no package on this PC needed for the stick")
    refused("without --no-package, the package still required", "run make-connection-package.sh mac phone2",
            m.make, gone, "E:", ["phone2"], "phone2", True, win, True)


if __name__ == "__main__":
    main()
