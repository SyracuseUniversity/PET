"""PET (D85, 2): build, or check, one ATAK connection package.

build: a data package (MANIFEST/manifest.xml) holding a phone's TAK client
certificate and a truststore with the demo CA only (.p12, which ATAK copies
into its cert folder), and one .pref (Corrections 3.25) with two blocks:
cot_streams, the host's TAK Server (<address>:<port>:ssl), and
com.atakmap.app_preferences, the plugin's pet_gateway_address and
pet_gateway_ca. NEVER the phone's gateway key (D85, a). The .p12 password
comes from the environment variable --password-env, never the command line.
Zip entries carry a fixed time, so the same inputs give the same bytes.

check: reads a package back as ATAK would (DOM), and prints one PASS or FAIL
per line: the manifest lists exactly the entries; the .pref's TAK stream and
gateway values; no gateway key anywhere; each .p12 opens with the password,
its format (modern or legacy), and its certificates chain to the demo CA.

Run with python3 -I, by make-connection-package.sh.
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile
import uuid
import xml.dom.minidom
import zipfile
from xml.sax.saxutils import escape, quoteattr

FIXED_TIME = (2026, 1, 1, 0, 0, 0)
GATEWAY_KEYS = ("pet_gateway_address", "pet_gateway_ca")
PREF_DIR = "certs/"


def entry(key, cls, value):
    return '    <entry key=%s class="class java.lang.%s">%s</entry>\n' % (quoteattr(key), cls, escape(value))


def pref_text(host, address, tak_port, gateway_port, truststore, client, password, ca_pem):
    cot = [
        entry("count", "Integer", "1"),
        entry("description0", "String", "PET " + host),
        entry("enabled0", "Boolean", "true"),
        entry("connectString0", "String", "%s:%s:ssl" % (address, tak_port)),
        entry("caLocation0", "String", "cert/" + truststore),
        entry("caPassword0", "String", password),
        entry("certificateLocation0", "String", "cert/" + client),
        entry("clientPassword0", "String", password),
        entry("useAuth0", "Boolean", "false"),
    ]
    app = [
        entry("pet_gateway_address", "String", "https://%s:%s" % (address, gateway_port)),
        entry("pet_gateway_ca", "String", ca_pem),
    ]
    return ("<?xml version='1.0' encoding='ASCII' standalone='yes'?>\n<preferences>\n"
            '  <preference version="1" name="cot_streams">\n' + "".join(cot) + "  </preference>\n"
            '  <preference version="1" name="com.atakmap.app_preferences">\n' + "".join(app)
            + "  </preference>\n</preferences>\n")


def manifest_text(uid, name, entries):
    contents = "".join('    <Content ignore="false" zipEntry=%s/>\n' % quoteattr(e) for e in entries)
    return ('<MissionPackageManifest version="2">\n  <Configuration>\n'
            '    <Parameter name="uid" value=%s/>\n    <Parameter name="name" value=%s/>\n'
            '    <Parameter name="onReceiveDelete" value="true"/>\n  </Configuration>\n'
            '  <Contents>\n%s  </Contents>\n</MissionPackageManifest>\n') % (quoteattr(uid), quoteattr(name), contents)


def build(a):
    password = os.environ[a.password_env]
    with open(a.ca, encoding="ascii") as f:
        ca_pem = f.read().strip() + "\n"
    truststore, client = os.path.basename(a.truststore), os.path.basename(a.client)
    name = "PET-%s-%s%s" % (a.host, a.phone, "-legacy" if a.legacy else "")
    uid = str(uuid.uuid5(uuid.NAMESPACE_URL, "pet-connection-package:" + name))
    pref_name = PREF_DIR + "pet-%s.pref" % a.host
    # the .p12 files first, then the .pref that names them
    entries = [PREF_DIR + truststore, PREF_DIR + client, pref_name]
    texts = {
        pref_name: pref_text(a.host, a.address, a.tak_port, a.gateway_port, truststore, client, password, ca_pem),
        "MANIFEST/manifest.xml": manifest_text(uid, name, entries),
    }
    if "pet_gateway_key" in texts[pref_name]:
        sys.exit("refusing: a gateway key in the .pref (D85, a)")
    os.makedirs(os.path.dirname(a.out), exist_ok=True)
    part = a.out + ".part"
    with zipfile.ZipFile(part, "w") as z:
        def put(arcname, data):
            info = zipfile.ZipInfo(arcname, FIXED_TIME)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o600 << 16
            z.writestr(info, data)
        put("MANIFEST/manifest.xml", texts["MANIFEST/manifest.xml"].encode("ascii"))
        for path in (a.truststore, a.client):
            with open(path, "rb") as f:
                put(PREF_DIR + os.path.basename(path), f.read())
        put(pref_name, texts[pref_name].encode("ascii"))
    os.replace(part, a.out)
    print("built %s (%s, uid %s)" % (a.out, name, uid))


def openssl(args, env_name, data, tmp):
    p12 = os.path.join(tmp, "in.p12")
    with open(p12, "wb") as f:
        f.write(data)
    r = subprocess.run(["openssl"] + args + ["-in", p12, "-passin", "env:" + env_name],
                       capture_output=True, text=True)
    os.remove(p12)
    return r


def check(a):
    ok = bad = 0

    def report(good, text):
        nonlocal ok, bad
        print(("PASS " if good else "FAIL ") + text)
        if good:
            ok += 1
        else:
            bad += 1

    with open(a.ca, encoding="ascii") as f:
        ca_pem = f.read().strip()
    z = zipfile.ZipFile(a.package)
    names = sorted(z.namelist())
    m = xml.dom.minidom.parseString(z.read("MANIFEST/manifest.xml"))
    listed = sorted(c.getAttribute("zipEntry") for c in m.getElementsByTagName("Content"))
    report(sorted(listed + ["MANIFEST/manifest.xml"]) == names, "the manifest lists exactly the package's entries: " + ", ".join(listed))
    params = {p.getAttribute("name"): p.getAttribute("value") for p in m.getElementsByTagName("Parameter")}
    report(params.get("onReceiveDelete") == "true" and bool(params.get("uid")),
           "manifest: name %s, uid %s, onReceiveDelete %s" % (params.get("name"), params.get("uid"), params.get("onReceiveDelete")))

    prefs = [n for n in names if n.endswith(".pref")]
    report(len(prefs) == 1, "one .pref: %s" % prefs)
    raw = z.read(prefs[0])
    report(b"pet_gateway_key" not in raw and all(b"pet_gateway_key" not in z.read(n) for n in names),
           "no gateway key anywhere in the package (D85, a)")
    blocks = {}
    for p in xml.dom.minidom.parseString(raw).getElementsByTagName("preference"):
        values = {}
        for e in p.getElementsByTagName("entry"):
            values[e.getAttribute("key")] = (e.getAttribute("class"), e.firstChild.nodeValue if e.firstChild else "")
        blocks[p.getAttribute("name")] = values
    report(sorted(blocks) == ["com.atakmap.app_preferences", "cot_streams"], "the .pref's blocks: %s" % sorted(blocks))
    cot = blocks.get("cot_streams", {})
    cs = cot.get("connectString0", ("", ""))[1]
    report(cs == "%s:%s:ssl" % (a.address, a.tak_port), "TAK Server: connectString0 %s" % cs)
    p12s = {n.rsplit("/", 1)[-1]: n for n in names if n.endswith(".p12")}
    for k in ("caLocation0", "certificateLocation0"):
        v = cot.get(k, ("", ""))[1]
        report(v.startswith("cert/") and v[5:] in p12s, "%s %s: a .p12 in the package" % (k, v))
    app = blocks.get("com.atakmap.app_preferences", {})
    report(sorted(app) == sorted(GATEWAY_KEYS), "the app block holds only %s" % ", ".join(sorted(app)))
    addr = app.get("pet_gateway_address", ("", ""))[1]
    report(addr == "https://%s:%s" % (a.address, a.gateway_port)
           and re.fullmatch(r"https://[A-Za-z0-9.\-\[\]:]+:[0-9]{1,5}", addr) is not None,
           "pet_gateway_address %s: https, a host and a port, nothing else" % addr)
    pem = "\n".join(l.strip() for l in app.get("pet_gateway_ca", ("", ""))[1].splitlines() if l.strip())
    report(pem == "\n".join(l.strip() for l in ca_pem.splitlines() if l.strip()), "pet_gateway_ca is the demo CA's certificate")
    report(all(c == "class java.lang.String" for c, _ in app.values()), "the gateway values are strings")

    with tempfile.TemporaryDirectory() as tmp:
        ca_file = os.path.join(tmp, "ca.pem")
        with open(ca_file, "w") as f:
            f.write(ca_pem + "\n")
        for short, full in sorted(p12s.items()):
            data = z.read(full)
            info = openssl(["pkcs12", "-info", "-noout"], a.password_env, data, tmp)
            fmt = "legacy" if "RC2" in info.stderr or "TripleDES" in info.stderr else (
                "modern" if "AES-256-CBC" in info.stderr else "unknown")
            if info.returncode != 0 and fmt == "legacy":
                info = openssl(["pkcs12", "-legacy", "-info", "-noout"], a.password_env, data, tmp)
            report(info.returncode == 0, "%s opens with the password (%s format)" % (short, fmt))
            want = "legacy" if a.legacy else "modern"
            report(fmt == want, "%s is in the %s format the package was made for" % (short, want))
            certs = openssl(["pkcs12", "-nokeys"] + (["-legacy"] if fmt == "legacy" else []), a.password_env, data, tmp)
            leaf = re.findall(r"-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----", certs.stdout, re.S)
            first = os.path.join(tmp, "first.pem")
            with open(first, "w") as f:
                f.write((leaf[0] if leaf else "") + "\n")
            v = subprocess.run(["openssl", "verify", "-CAfile", ca_file, first], capture_output=True, text=True)
            subj = subprocess.run(["openssl", "x509", "-in", first, "-noout", "-subject"], capture_output=True, text=True)
            report(v.returncode == 0, "%s: %s, verified against the demo CA" % (short, subj.stdout.strip()))
    print("PET package check: %d passed, %d failed" % (ok, bad))
    return bad == 0


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = p.add_subparsers(dest="cmd", required=True)
    b = sub.add_parser("build")
    for k in ("host", "phone", "address", "tak_port", "gateway_port", "ca", "truststore", "client",
              "password_env", "out"):
        b.add_argument("--" + k.replace("_", "-"), required=True)
    b.add_argument("--legacy", action="store_true")
    c = sub.add_parser("check")
    for k in ("package", "address", "tak_port", "gateway_port", "ca", "password_env"):
        c.add_argument("--" + k.replace("_", "-"), required=True)
    c.add_argument("--legacy", action="store_true")
    a = p.parse_args()
    if a.cmd == "build":
        build(a)
    else:
        sys.exit(0 if check(a) else 1)


if __name__ == "__main__":
    main()
