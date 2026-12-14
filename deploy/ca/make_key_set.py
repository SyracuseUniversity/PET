"""PET (D111): a numbered key set for the teammates' package, made on this PC.

One key set works on any member's Mac and any of their devices (an Android
phone or BlueStacks): its own demo CA, the Mac's server certificate for
127.0.0.1, TAK's stores, one device certificate ("pet-device") with its
connection package (TAK's current .p12 format, which ATAK reads with its
own crypto on Android 8.0 and newer; the older format's truststore held no
certificate ATAK would trust, Corrections 3.57), one gateway key, and the
Mac's TAK database passwords. Nothing comes from this PC's own set
(PET_demo_secrets) or the old mac set. Generic names only: the Mac is
"mac" (the kit's host), the device "pet-device".

  make --set N     makes PET-secrets\\PET_key_sets\\key-set-N\\ (N is 1 to 5;
                   refused if it exists): the secrets first, from Python's
                   secrets module, then, inside Linux with PET_KEY_SET_DIR
                   naming the folder, deploy/ca's make-ca.sh,
                   issue-server-cert.sh mac, issue-tak-certs.sh mac
                   pet-device and make-connection-package.sh mac
                   pet-device. The CA's key and its
                   passphrase stay in that folder, on this PC alone.
  stage --set N --out <folder>
                   writes <folder>\\key-set-N\\ for the package:
                     pet-secrets\\   what the kit copies into ~/pet-secrets,
                                    with SHA256SUMS, the manifest pet-mac.sh
                                    up checks (make_mac_usb.py's list, D89)
                     pet-device\\    the connection package, with its own
                                    SHA256SUMS
                     README.txt
                   It refuses the CA's key or passphrase anywhere in it
                   (package members too), any value of this PC's own
                   secrets file, and reads every file back.
  add-host --set N --host win
                   D115, 2, d: the same key set for the Windows kit's host,
                   "win": hosts\\win.env (127.0.0.1), issue-server-cert.sh
                   win ("PET win 127.0.0.1", from the set's own CA),
                   issue-tak-certs.sh win --no-phones (TAK's stores and
                   admin), the set's own pet-device certificate copied in
                   (shared with the Mac, not reissued), then
                   make-connection-package.sh win pet-device (ATAK's server
                   "PET win"). The CA, the device certificate, the gateway
                   key and the database passwords are the Mac's.
  stage --set N --host win --out <folder>
                   the same layout for the Windows package.

Run with this PC's Python (Windows), python -I. Its set checks are
make_mac_usb.py's (deploy\\ca\\test_make_mac_usb.py); the package's scan
(deploy\\mackit\\test_make_package_zip.py) checks what it stages.
"""
import argparse
import hashlib
import os
import secrets
import string
import subprocess
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True  # no __pycache__ beside the scripts
import make_mac_usb as usb  # noqa: E402  the D89 set's checks, shared

# D118: C:\atak-civ-sdk\PET-secrets, beside the repository, outside git.
PET_SECRETS = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(HERE))), "PET-secrets")
SETS = os.path.join(PET_SECRETS, "PET_key_sets")
PC_SECRETS = os.path.join(PET_SECRETS, "PET_demo_secrets")
HOST = "mac"
DEVICE = "pet-device"
# The Mac reads these names (lib.sh, up.sh, ledger.sh); a key set keeps them so.
DB_NAMES = (("PET_TAK_DB_PASSWORD", "PET_TAK_DB_PASSWORD"),
            ("PET_TAK_DB_ADMIN_PASSWORD", "PET_TAK_DB_ADMIN_PASSWORD"))
PACKAGES = (f"PET-{HOST}-{DEVICE}.zip",)
# D115, 2, d: the hosts a key set serves; "mac" is made with the set.
HOSTS = ("mac", "win")
# --exec: no shell in between, so the CA's name keeps its spaces.
WSL = ["wsl.exe", "-d", "Ubuntu", "-u", "darre", "--exec"]

README = """PET KEY SET {n}: SIMULATED DEMONSTRATION SECRETS, FOR THE PET TEAM ONLY

This folder holds secrets: a TAK Server certificate and its key, TAK's
certificate stores, the gateway's key for a device, database passwords,
and a device's connection package (its TAK certificate, its key and their
passwords). Keep it only where the package itself is kept. Never copy it
anywhere else, never email it or put it in a chat.

  pet-secrets/  the kit copies this into ~/pet-secrets on your Mac
                (sh pet-mac.sh secrets), and checks it against its
                SHA256SUMS
  pet-device/   the device's connection package: the kit pushes it to
                your phone, ATAK imports it, and the kit deletes every copy
                left on the device (sh pet-mac.sh package)

Key set {n} is for demonstrations with simulated labels only. When PET goes
public every key and certificate in it is replaced, never reused.
"""

README_WIN = """PET KEY SET {n}: SIMULATED DEMONSTRATION SECRETS, FOR THE PET TEAM ONLY

This folder holds secrets: a TAK Server certificate and its key, TAK's
certificate stores, the gateway's key for a device, database passwords,
and a device's connection package (its TAK certificate, its key and their
passwords). Keep it only where the package itself is kept, never in a
OneDrive, Google Drive or Dropbox folder. Never copy it anywhere else,
never email it or put it in a chat.

  pet-secrets/  the kit copies this into its own WSL distribution (PET
                secrets), and checks it against its SHA256SUMS
  pet-device/   the device's connection package: the kit pushes it to
                your phone or BlueStacks, ATAK imports it, and the kit
                deletes every copy left on the device (PET package)

Key set {n} is for demonstrations with simulated labels only. When PET goes
public every key and certificate in it is replaced, never reused.
"""


class Refused(Exception):
    pass


def password():
    alphabet = string.ascii_letters + string.digits
    return "".join(secrets.choice(alphabet) for _ in range(32))


def set_dir(n):
    if not 1 <= n <= 5:
        raise Refused(f"key set {n}: the builder makes key sets 1 to 5")
    return os.path.join(SETS, f"key-set-{n}")


def wsl_path(p):
    p = os.path.abspath(p)
    drive, rest = os.path.splitdrive(p)
    return "/mnt/" + drive[0].lower() + rest.replace("\\", "/")


def write_text(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="ascii", newline="\n") as f:
        f.write(text)


def run_wsl(n, folder, script, *args):
    env_cmd = ["env", f"PET_KEY_SET_DIR={wsl_path(folder)}", f"PET_CA_CN=PET demo CA, key set {n},",
               "sh", f"/mnt/c/atak-civ-sdk/PET/deploy/ca/{script}", *args]
    r = subprocess.run(WSL + env_cmd, capture_output=True, text=True,
                       env=dict(os.environ, MSYS_NO_PATHCONV="1"))
    log = os.path.join(folder, "make.log")
    with open(log, "a", encoding="utf-8", newline="\n") as f:
        f.write(f"== {script} {' '.join(args)}: exit {r.returncode}\n{r.stdout}{r.stderr}\n")
    if r.returncode:
        raise Refused(f"{script} {' '.join(args)} failed (exit {r.returncode}): see {log}")
    print(f"ok   {script} {' '.join(args)}")


def make(n):
    folder = set_dir(n)
    if os.path.exists(folder):
        raise Refused(f"{folder} exists: key set {n} is made once (a new set needs a new number)")
    os.makedirs(folder)
    write_text(os.path.join(folder, "hosts", f"{HOST}.env"),
               "PET_BIND_ADDR=127.0.0.1\nPET_CERT_IPS=127.0.0.1\nPET_CERT_DNS=\n")
    write_text(os.path.join(folder, "secrets.env"), "".join([
        f"PET_TAK_DB_PASSWORD={password()}\n",
        f"PET_TAK_DB_ADMIN_PASSWORD={password()}\n",
        f"PET_GATEWAY_PHONE_KEYS={DEVICE}:{password()}\n",
        f"PET_CA_KEY_PASSPHRASE={password()}\n",
        f"PET_TAK_PHONE_P12_PASSWORD={password()}\n"]))
    print(f"ok   {folder}: the secrets made (never printed)")
    run_wsl(n, folder, "make-ca.sh")
    run_wsl(n, folder, "issue-server-cert.sh", HOST)
    run_wsl(n, folder, "issue-tak-certs.sh", HOST, DEVICE)
    run_wsl(n, folder, "make-connection-package.sh", HOST, DEVICE)
    files, members = assemble(folder)
    print(f"ok   key set {n}: {len(files)} files for pet-secrets and {len(members)} packages pass the set's checks")


def pc_values():
    """This PC's own secrets: every value of its secrets file, and its CA key's body."""
    vals = []
    data = open(os.path.join(PC_SECRETS, "secrets.env"), encoding="ascii").read()
    for line in data.splitlines():
        _, _, v = line.partition("=")
        for part in v.split(","):
            part = part.split(":", 1)[-1]
            if len(part) >= 12:
                vals.append(part.encode())
    key = open(os.path.join(PC_SECRETS, "ca", "ca.key"), "rb").read()
    vals.append(b"".join(l for l in key.splitlines() if l and not l.startswith(b"-----"))[:64])
    return vals


def add_host(n, host):
    """D115, 2, d: the set's second host (win), sharing its CA, device
    certificate, gateway key and passwords."""
    folder = set_dir(n)
    if host not in HOSTS or host == HOST:
        raise Refused(f"add-host makes {', '.join(h for h in HOSTS if h != HOST)} only")
    if not os.path.isfile(os.path.join(folder, "ca", "ca.key")):
        raise Refused(f"no {folder}\\ca: make --set {n} first")
    for rel in (("hosts", f"{host}.env"), ("tls", host), ("tak", host), ("packages", host)):
        if os.path.exists(os.path.join(folder, *rel)):
            raise Refused(f"{os.path.join(folder, *rel)} exists: the host {host} is made once")
    shared = os.path.join(folder, "tak", HOST, "phones")
    for f in (f"{DEVICE}.pem", f"{DEVICE}.key", f"{DEVICE}.p12"):
        if not os.path.isfile(os.path.join(shared, f)):
            raise Refused(f"no {os.path.join(shared, f)}: the set's device certificate is missing")
    write_text(os.path.join(folder, "hosts", f"{host}.env"),
               "PET_BIND_ADDR=127.0.0.1\nPET_CERT_IPS=127.0.0.1\nPET_CERT_DNS=\n")
    run_wsl(n, folder, "issue-server-cert.sh", host)
    run_wsl(n, folder, "issue-tak-certs.sh", host, "--no-phones")
    phones = os.path.join(folder, "tak", host, "phones")
    for f in (f"{DEVICE}.pem", f"{DEVICE}.key", f"{DEVICE}.p12"):
        with open(os.path.join(shared, f), "rb") as s, open(os.path.join(phones, f), "wb") as d:
            d.write(s.read())
    with open(os.path.join(shared, f"{DEVICE}.pem"), "rb") as s, \
            open(os.path.join(folder, "tak", host, "files", f"{DEVICE}.pem"), "wb") as d:
        d.write(s.read())
    print(f"ok   the set's {DEVICE} certificate shared with {host} (not reissued)")
    run_wsl(n, folder, "make-connection-package.sh", host, DEVICE)
    files, members = assemble(folder, host)
    print(f"ok   key set {n} for {host}: {len(files)} files for pet-secrets and {len(members)} package pass the set's checks")


def assemble(folder, host=HOST):
    """The set's pet-secrets files {path: bytes} (make_mac_usb.py's list) and
    its packages {name: bytes} for one host, after every check."""
    notes = []
    usb.HOST = host
    files, addr, made = usb.the_set(folder, [DEVICE], DEVICE, False, notes, usb_link=True,
                                    no_package=True, db_names=DB_NAMES)
    if made or addr != "127.0.0.1":
        raise Refused(f"the set is not complete: {made or addr}")
    if any(k.startswith("PET_CA_KEY_PASSPHRASE") for k in files["secrets.env"].decode().splitlines()):
        raise Refused("secrets.env would carry the CA's passphrase")
    packages = {}
    for name in (f"PET-{host}-{DEVICE}.zip",):
        path = os.path.join(folder, "packages", host, name)
        if not os.path.isfile(path):
            raise Refused(f"no {path}")
        data = open(path, "rb").read()
        with zipfile.ZipFile(path) as z:
            members = {m: z.read(m) for m in z.namelist()}
        prefs = [v for m, v in members.items() if m.endswith(".pref")]
        if "MANIFEST/manifest.xml" not in members or len(prefs) != 1:
            raise Refused(f"{name} is not a connection package")
        if b"127.0.0.1:8089:ssl" not in prefs[0] or b"pet_gateway_key" in prefs[0]:
            raise Refused(f"{name}: its .pref does not name 127.0.0.1, or holds a gateway key (D85, a)")
        usb.leaks({}, members, os.path.join(folder, "ca"), passphrase(folder))
        packages[name] = data
    usb.leaks(files, {}, os.path.join(folder, "ca"), passphrase(folder))
    pcv = pc_values()
    for name, data in list(files.items()) + list(packages.items()):
        if any(v in data for v in pcv):
            raise Refused(f"{name} holds a value of this PC's own secrets")
    for name, data in packages.items():
        with zipfile.ZipFile(os.path.join(folder, "packages", host, name)) as z:
            for m in z.namelist():
                if any(v in z.read(m) for v in pcv):
                    raise Refused(f"{name}: {m} holds a value of this PC's own secrets")
    return files, packages


def passphrase(folder):
    env = usb.env_lines(open(os.path.join(folder, "secrets.env"), "rb").read(), "secrets.env")
    return env.get("PET_CA_KEY_PASSPHRASE", "")


def sums(files):
    return "".join(f"{hashlib.sha256(d).hexdigest()}  {p}\n" for p, d in sorted(files.items())).encode("ascii")


def stage(n, out, host=HOST):
    folder = set_dir(n)
    if not os.path.isdir(folder):
        raise Refused(f"no {folder}: make --set {n} first")
    if host not in HOSTS:
        raise Refused(f"no host {host}: {', '.join(HOSTS)}")
    target = os.path.join(out, f"key-set-{n}")
    if os.path.exists(target):
        raise Refused(f"{target} exists")
    files, packages = assemble(folder, host)
    layout = {f"pet-secrets/{p}": d for p, d in files.items()}
    layout["pet-secrets/SHA256SUMS"] = sums(files)
    layout.update({f"pet-device/{p}": d for p, d in packages.items()})
    layout["pet-device/SHA256SUMS"] = sums(packages)
    layout["README.txt"] = (README_WIN if host == "win" else README).format(n=n).encode("ascii")
    for rel, data in layout.items():
        p = os.path.join(target, *rel.split("/"))
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as f:
            f.write(data)
    for rel, data in layout.items():
        if open(os.path.join(target, *rel.split("/")), "rb").read() != data:
            raise Refused(f"{rel} did not read back")
    print(f"ok   {target}: pet-secrets ({len(files)} files and SHA256SUMS), pet-device "
          f"({len(packages)} packages and SHA256SUMS), README.txt; each read back")
    for rel in sorted(layout):
        print(f"       {rel}")


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = p.add_subparsers(dest="cmd", required=True)
    m = sub.add_parser("make")
    m.add_argument("--set", type=int, required=True)
    s = sub.add_parser("stage")
    s.add_argument("--set", type=int, required=True)
    s.add_argument("--host", default=HOST, choices=HOSTS)
    s.add_argument("--out", required=True)
    h = sub.add_parser("add-host")
    h.add_argument("--set", type=int, required=True)
    h.add_argument("--host", required=True, choices=[x for x in HOSTS if x != HOST])
    a = p.parse_args()
    try:
        if a.cmd == "make":
            make(a.set)
        elif a.cmd == "add-host":
            add_host(a.set, a.host)
        else:
            stage(a.set, a.out, a.host)
    except (Refused, usb.Refused) as e:
        sys.exit(f"PET: refusing: {e}")


if __name__ == "__main__":
    main()
