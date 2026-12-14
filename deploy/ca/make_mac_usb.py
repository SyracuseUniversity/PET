"""PET (D89): make the Mac's USB folder, or delete it after the meeting.

make: from this PC's PET_demo_secrets, exactly the list of Corrections
3.31 as D89 settled it, for the Mac, once its address is known
(hosts\\mac.env), into <drive>\\pet-secrets\\ on a removable drive the user
names, with SHA256SUMS, each file's SHA-256, which pet-mac.sh up checks on
the Mac before using anything (D89, 3):
  hosts/mac.env               the Mac's address (D88, b)
  secrets.env                 made here: the Mac's two TAK database
                              passwords, made once and kept in this PC's
                              secrets file as PET_MAC_TAK_DB_PASSWORD and
                              PET_MAC_TAK_DB_ADMIN_PASSWORD (D89, a), and
                              the gateway keys of the phones named
  ca/ca.pem                   the demo CA's certificate, never its key
  tls/mac/server.pem, .key    the Mac's server certificate and key
  tak/mac/files/*             TAK's stores, as issue-tak-certs.sh made them
  tak/mac/phones/<name>.pem   each TAK client's certificate, which up.sh
                              registers; never its key or .p12 (D89, c)
  packages/PET-mac-<name>.zip the ATAK client's connection package (D89,
                              c), BlueStacks Air's then; not with
                              --no-package (D105, 3): Dominick's phone,
                              phone2 (--client), gets its package from
                              this PC, so the stick carries none (D86)
It refuses: the demo CA's key or passphrase anywhere in the set, and any
file not on the list (D89, 2); a drive that is not removable and not on
the USB bus, the system drive, and any drive with a sync root of OneDrive,
another Cloud Files provider, Google Drive for desktop or Dropbox (D89, 3);
a pet-secrets folder already on the drive; a documentation address (RFC
5737) unless --dry-run; a loopback address unless --usb-link. --dry-run
does everything but write, here or on the drive.
--usb-link (D103, a; Corrections 3.47): the phone on a USB cable to the
Mac, through adb reverse (pet-mac.sh phone): the Mac's address is then
127.0.0.1 and nothing else, which its server certificate, TAK's and the
package all name, so the set stays valid wherever the Mac is.

delete: after the meeting (D89, 4), <drive>\\pet-secrets\\ checked against
its SHA256SUMS, then each listed file and the manifest deleted; anything
else is left in place and named.

Run with this PC's Python (Windows), python -I. Its test:
deploy\\ca\\test_make_mac_usb.py.
"""
import argparse
import ctypes
import glob
import hashlib
import ipaddress
import json
import os
import re
import secrets
import shutil
import sqlite3
import ssl
import string
import subprocess
import sys
import tempfile
import zipfile

SECRETS = r"C:\atak-civ-sdk\PET-secrets\PET_demo_secrets"  # D118
HOST = "mac"
OUT = "pet-secrets"
MANIFEST = "SHA256SUMS"
ADDRESS_NAMES = ("PET_BIND_ADDR", "PET_CERT_IPS", "PET_CERT_DNS")
VALUE = re.compile(r"[A-Za-z0-9.,:-]*")
DOC_NETS = [ipaddress.ip_network(n) for n in ("192.0.2.0/24", "198.51.100.0/24", "203.0.113.0/24")]
NAME = re.compile(r"[A-Za-z0-9_-]+")
DB_NAMES = (("PET_TAK_DB_PASSWORD", "PET_MAC_TAK_DB_PASSWORD"),
            ("PET_TAK_DB_ADMIN_PASSWORD", "PET_MAC_TAK_DB_ADMIN_PASSWORD"))
TAK_STORES = ("truststore-root.jks", "fed-truststore.jks", "ca.pem", "admin.pem", "admin.p12")


class Refused(Exception):
    pass


def refuse(why):
    raise Refused(why)


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def read(path):
    with open(path, "rb") as f:
        return f.read()


def need(path, how):
    """A file the set needs, or a refusal naming what makes it."""
    if not os.path.isfile(path):
        refuse(f"no {path}: {how}")
    return read(path)


def env_lines(data, where):
    """KEY=value lines of a settings or secrets file, as sh reads them."""
    if b"\r" in data:
        refuse(f"{where} has Windows line ends: sh on the Mac would read them into the values")
    out = {}
    for line in data.decode("ascii").splitlines():
        if not line or line.startswith("#"):
            continue
        k, sep, v = line.partition("=")
        if not sep:
            refuse(f"{where}: not KEY=value: {line[:40]}")
        out[k] = v
    return out


def address(src, dry_run, usb_link=False):
    """The Mac's address from hosts\\mac.env, as lib.sh reads it (D88, b):
    one on the demo network, or with usb_link 127.0.0.1 alone (D103, a)."""
    path = os.path.join(src, "hosts", HOST + ".env")
    if not os.path.isfile(path):
        refuse(f"no {path}: the Mac's address is not known yet (D72, 6)")
    data = read(path)
    env = env_lines(data, path)
    for k, v in env.items():
        if k not in ADDRESS_NAMES or not VALUE.fullmatch(v):
            refuse(f"{path} may set only {', '.join(ADDRESS_NAMES)}: {k}")
    try:
        a = ipaddress.IPv4Address(env.get("PET_BIND_ADDR", ""))
    except ValueError:
        refuse(f"PET_BIND_ADDR in {path} is not an IPv4 address")
    if usb_link:
        if str(a) != "127.0.0.1":
            refuse(f"--usb-link: PET_BIND_ADDR must be 127.0.0.1 (the phone by USB cable), not {a}")
    elif a.is_loopback:
        refuse(f"PET_BIND_ADDR {a} is a loopback address: for the phone on a USB cable, --usb-link (D103, a)")
    if a.is_unspecified or a.is_multicast:
        refuse(f"PET_BIND_ADDR {a} is not an address on the demo network")
    if any(a in n for n in DOC_NETS) and not dry_run:
        refuse(f"PET_BIND_ADDR {a} is a documentation address (RFC 5737): a test, not the Mac's")
    ips = [i for i in env.get("PET_CERT_IPS", "").split(",") if i]
    if str(a) not in ips:
        refuse(f"PET_CERT_IPS in {path} does not name PET_BIND_ADDR {a}")
    return str(a), ips[0], data


def make_password():
    alphabet = string.ascii_letters + string.digits
    return "".join(secrets.choice(alphabet) for _ in range(32))


def secrets_env(src, phones, notes, db_names=DB_NAMES):
    """The Mac's secrets.env: its database passwords and the named phones'
    gateway keys, nothing else. Returns (bytes, passphrase, missing): a
    database password not yet kept here stands in as a placeholder, and is
    made only once the whole set has passed (make)."""
    path = os.path.join(src, "secrets.env")
    pc = env_lines(read(path), path)
    made = []
    for _, kept in db_names:
        if not pc.get(kept):
            made.append(kept)
            pc[kept] = "not-yet-made-0000000000000000000"
    keys = dict(p.partition(":")[::2] for p in pc.get("PET_GATEWAY_PHONE_KEYS", "").split(",") if p)
    pairs = []
    for p in phones:
        if len(keys.get(p, "")) < 16:
            refuse(f"no gateway key for {p} in this PC's PET_GATEWAY_PHONE_KEYS")
        pairs.append(f"{p}:{keys[p]}")
    lines = [f"{name}={pc[kept]}" for name, kept in db_names]
    lines.append("PET_GATEWAY_PHONE_KEYS=" + ",".join(pairs))
    for k in made:
        notes.append(f"{k} is not in this PC's secrets file yet: made there on writing (D89, a)")
    return ("\n".join(lines) + "\n").encode("ascii"), pc.get("PET_CA_KEY_PASSPHRASE", ""), made


def cert(path):
    try:
        return ssl._ssl._test_decode_cert(path)
    except Exception as e:  # not a certificate, or not readable as one
        refuse(f"{path} is not a certificate: {e}")


def the_set(src, phones, bluestacks, dry_run, notes, usb_link=False, no_package=False,
            db_names=DB_NAMES):
    """db_names: D111's key sets keep the Mac's passwords under the names the Mac reads."""
    """Every file of the USB folder: {relative path: bytes}, by D89's list."""
    addr, cert_name, host_env = address(src, dry_run, usb_link)
    files = {f"hosts/{HOST}.env": host_env}
    files["secrets.env"], passphrase, made = secrets_env(src, phones, notes, db_names)
    ca_dir = os.path.join(src, "ca")
    files["ca/ca.pem"] = need(os.path.join(ca_dir, "ca.pem"), "run make-ca.sh")
    if b"PRIVATE KEY" in files["ca/ca.pem"]:
        refuse("ca\\ca.pem holds a private key")
    tls = os.path.join(src, "tls", HOST)
    for f in ("server.pem", "server.key"):
        files[f"tls/{HOST}/{f}"] = need(os.path.join(tls, f), f"run issue-server-cert.sh {HOST}")
    srv, ca = cert(os.path.join(tls, "server.pem")), cert(os.path.join(ca_dir, "ca.pem"))
    if ("IP Address", addr) not in srv.get("subjectAltName", ()):
        refuse(f"tls\\{HOST}\\server.pem does not name {addr}: run issue-server-cert.sh {HOST} again")
    if srv.get("issuer") != ca.get("subject"):
        refuse(f"tls\\{HOST}\\server.pem is not from the demo CA")
    tak = os.path.join(src, "tak", HOST)
    clients = sorted(os.path.basename(p)[:-4] for p in glob.glob(os.path.join(tak, "phones", "*.pem")))
    if bluestacks not in clients:
        refuse(f"no TAK certificate for {bluestacks} in tak\\{HOST}\\phones: run issue-tak-certs.sh {HOST} with it")
    want = sorted(TAK_STORES + (cert_name + ".jks",) + tuple(c + ".pem" for c in clients))
    if not os.path.isdir(os.path.join(tak, "files")):
        refuse(f"no tak\\{HOST}\\files: run issue-tak-certs.sh {HOST}")
    have = sorted(os.listdir(os.path.join(tak, "files")))
    if have != want:
        refuse(f"tak\\{HOST}\\files is not exactly TAK's stores: extra {sorted(set(have) - set(want))}, "
               f"missing {sorted(set(want) - set(have))}")
    for f in want:
        files[f"tak/{HOST}/files/{f}"] = read(os.path.join(tak, "files", f))
    if files[f"tak/{HOST}/files/ca.pem"] != files["ca/ca.pem"]:
        refuse(f"tak\\{HOST}\\files\\ca.pem is not the demo CA's certificate")
    for c in clients:
        files[f"tak/{HOST}/phones/{c}.pem"] = read(os.path.join(tak, "phones", c + ".pem"))
    members = {}
    if not no_package:
        pkg = f"PET-{HOST}-{bluestacks}.zip"
        files[f"packages/{pkg}"] = need(os.path.join(src, "packages", HOST, pkg),
                                        f"run make-connection-package.sh {HOST} {bluestacks}")
        with zipfile.ZipFile(os.path.join(src, "packages", HOST, pkg)) as z:
            members = {n: z.read(n) for n in z.namelist()}
        prefs = [v for n, v in members.items() if n.endswith(".pref")]
        if "MANIFEST/manifest.xml" not in members or len(prefs) != 1:
            refuse(f"{pkg} is not a connection package (make-connection-package.sh {HOST} {bluestacks})")
        if f"{addr}:8089:ssl".encode() not in prefs[0] or b"pet_gateway_key" in prefs[0]:
            refuse(f"{pkg}: its .pref does not name {addr}, or holds a gateway key (D85, a)")
    leaks(files, members, ca_dir, passphrase)
    return files, addr, made


def leaks(files, members, ca_dir, passphrase):
    """D89, 2: never the demo CA's key, nor its passphrase, anywhere."""
    key = need(os.path.join(ca_dir, "ca.key"), "the demo CA's key is needed to look for it")
    body = b"".join(l for l in key.splitlines() if l and not l.startswith(b"-----"))
    marks = [key, body[:64]] + ([passphrase.encode()] if passphrase else [])
    for name, data in list(files.items()) + [(f"package member {n}", v) for n, v in members.items()]:
        if any(m and m in data for m in marks):
            refuse(f"{name} holds the demo CA's key or its passphrase")
        if b"PET_CA_KEY_PASSPHRASE" in data:
            refuse(f"{name} names PET_CA_KEY_PASSPHRASE")


class Windows:
    """What the drive checks ask of Windows, read-only."""

    def drive_type(self, root):
        return ctypes.windll.kernel32.GetDriveTypeW(root)

    def bus_type(self, letter):
        r = subprocess.run(["powershell", "-NoProfile", "-Command",
                            f"(Get-Partition -DriveLetter {letter} | Get-Disk).BusType"],
                           capture_output=True, text=True)
        return r.stdout.strip()

    def system_drive(self):
        return os.environ.get("SystemDrive", "C:").upper()

    def root(self, letter):
        return letter + ":\\"

    def sync_roots(self):
        """Every folder a sync service keeps: Cloud Files providers (OneDrive
        among them), OneDrive's own, Google Drive for desktop's, Dropbox's."""
        import winreg
        roots = [os.environ[v] for v in ("OneDrive", "OneDriveConsumer", "OneDriveCommercial") if os.environ.get(v)]
        base = r"SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\SyncRootManager"
        try:
            with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, base) as k:
                for i in range(winreg.QueryInfoKey(k)[0]):
                    try:
                        with winreg.OpenKey(k, winreg.EnumKey(k, i) + r"\UserSyncRoots") as u:
                            for j in range(winreg.QueryInfoKey(u)[1]):
                                roots.append(winreg.EnumValue(u, j)[1])
                    except OSError:
                        pass
        except OSError:
            pass
        roots += self.google_drive_roots()
        dropbox = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Dropbox", "info.json")
        if os.path.isfile(dropbox):
            for acct in json.load(open(dropbox)).values():
                if isinstance(acct, dict) and acct.get("path"):
                    roots.append(acct["path"])
        return roots

    def google_drive_roots(self):
        """Google Drive for desktop's roots, from a copy of its own database
        (the live one is left alone; the copy is deleted)."""
        src = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Google", "DriveFS", "root_preference_sqlite.db")
        if not os.path.isfile(src):
            return []
        tmp = tempfile.mkdtemp()
        try:
            for s in ("", "-wal", "-shm"):
                if os.path.isfile(src + s):
                    shutil.copy(src + s, os.path.join(tmp, "r.db" + s))
            c = sqlite3.connect(os.path.join(tmp, "r.db"))
            try:
                rows = c.execute("select last_seen_absolute_path, root_path from roots").fetchall()
            finally:
                c.close()
            return [p for row in rows for p in row if p and re.match(r"[A-Za-z]:\\", p)]
        finally:
            shutil.rmtree(tmp, ignore_errors=True)


def drive(arg, win):
    """The drive the user named, if PET's rules allow it (D89, 3)."""
    m = re.fullmatch(r"([A-Za-z]):?\\?", arg)
    if not m:
        refuse(f"{arg}: name a drive, like E:")
    letter = m.group(1).upper()
    root = win.root(letter)
    if letter + ":" == win.system_drive():
        refuse(f"{letter}: is the system drive")
    t = win.drive_type(letter + ":\\")
    if t == 2:
        kind = "removable"
    elif t == 3 and win.bus_type(letter) in ("USB", "SD", "MMC"):
        kind = f"a disk on the {win.bus_type(letter)} bus"
    else:
        refuse(f"{letter}: is not a removable drive, nor a disk on the USB bus (Windows' drive type {t})")
    for r in win.sync_roots():
        if os.path.splitdrive(os.path.abspath(r))[0].upper() == letter + ":":
            refuse(f"{letter}: holds a folder a sync service keeps ({r}): never there (D89, 3)")
    return letter, root, kind


def write(files, target):
    """Writes the set and its manifest, then reads every file back."""
    os.makedirs(target)
    for rel, data in files.items():
        p = os.path.join(target, *rel.split("/"))
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as f:
            f.write(data)
    lines = "".join(f"{sha256(files[r])}  {r}\n" for r in sorted(files))
    with open(os.path.join(target, MANIFEST), "wb") as f:
        f.write(lines.encode("ascii"))
    found = sorted(os.path.relpath(os.path.join(d, n), target).replace("\\", "/")
                   for d, _, ns in os.walk(target) for n in ns)
    if found != sorted(list(files) + [MANIFEST]):
        refuse(f"{target} holds other files than the set: {sorted(set(found) - set(files) - {MANIFEST})}")
    for rel, data in files.items():
        if sha256(read(os.path.join(target, *rel.split("/")))) != sha256(data):
            refuse(f"{rel} did not read back as written")
    return sha256(lines.encode("ascii"))


def keep_db_passwords(src, made):
    """D89, a: the Mac's database passwords, made once, kept here."""
    path = os.path.join(src, "secrets.env")
    data = read(path)
    add = "".join(f"{k}={make_password()}\n" for k in made)
    with open(path, "ab") as f:
        f.write((b"" if data.endswith(b"\n") else b"\n") + add.encode("ascii"))


def make(src, drive_arg, phones, bluestacks, dry_run, win, usb_link=False, no_package=False):
    for p in phones + [bluestacks]:
        if not NAME.fullmatch(p):
            refuse(f"bad name: {p}")
    letter, root, kind = drive(drive_arg, win)
    target = os.path.join(root, OUT)
    if os.path.exists(target):
        refuse(f"{target} exists: delete the last copy first (--delete {letter}:)")
    notes = []
    files, addr, made = the_set(src, phones, bluestacks, dry_run, notes, usb_link, no_package)
    print(f"ok   {letter}: is {kind}, with no sync service's folder on it")
    print(f"ok   the set for the Mac at {addr}: {len(files)} files, all on D89's list; "
          f"no CA key or passphrase in any of them")
    for rel in sorted(files):
        print(f"       {rel} ({len(files[rel])} bytes)")
    for n in notes:
        print(f"note {n}")
    if dry_run:
        print(f"PET: --dry-run: nothing written; it would go to {target}")
        return
    if made:
        # The whole set has passed: make the missing passwords and keep them
        # here, then build the set again, so it holds the ones kept.
        keep_db_passwords(src, made)
        files, addr, made = the_set(src, phones, bluestacks, dry_run, [], usb_link, no_package)
        if made:
            refuse("the database passwords did not keep in this PC's secrets file")
    m = write(files, target)
    print(f"ok   written to {target} and read back; {MANIFEST} (its SHA-256 {m}) lists all {len(files)}")
    print("PET: on the Mac, sh pet-mac.sh up checks it before using anything; after the meeting, "
          f"--delete {letter}: (D89, 4)")


def delete(drive_arg, win):
    letter, root, _ = drive(drive_arg, win)
    target = os.path.join(root, OUT)
    m = os.path.join(target, MANIFEST)
    if not os.path.isfile(m):
        refuse(f"no {m}: not a PET USB folder, so nothing is deleted")
    listed = {}
    for line in read(m).decode("ascii").splitlines():
        h, _, rel = line.partition("  ")
        if not re.fullmatch(r"[0-9a-f]{64}", h) or not rel or ".." in rel.split("/"):
            refuse(f"{m}: not a manifest line: {line[:60]}")
        listed[rel] = h
    changed = [r for r, h in listed.items()
               if os.path.isfile(os.path.join(target, *r.split("/")))
               and sha256(read(os.path.join(target, *r.split("/")))) != h]
    for r in listed:
        p = os.path.join(target, *r.split("/"))
        if os.path.isfile(p):
            os.remove(p)
    os.remove(m)
    for d, _, _ in sorted(os.walk(target), key=lambda w: -len(w[0])):
        if not os.listdir(d):
            os.rmdir(d)
    if changed:
        print(f"note changed since it was written (deleted all the same): {', '.join(changed)}")
    if os.path.exists(target):
        left = [os.path.relpath(os.path.join(d, n), target) for d, _, ns in os.walk(target) for n in ns]
        print(f"PET: {len(listed)} listed files and the manifest deleted; left, not on the list: {left}")
        return 1
    print(f"ok   {target} deleted: {len(listed)} files and the manifest (D89, 4)")
    return 0


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--drive", help="the removable drive to write to, e.g. E:")
    p.add_argument("--client", "--bluestacks", dest="client",
                   help="the ATAK client whose connection package goes too, and whose TAK certificate it is "
                        "(issue-tak-certs.sh mac <name>): Dominick's phone, phone2 (D103); BlueStacks Air before")
    p.add_argument("--no-package", action="store_true",
                   help="leave the client's connection package off the stick: it is imported on the phone "
                        "from this PC (D105, 3; D86: the fewest copies)")
    p.add_argument("--usb-link", action="store_true",
                   help="the phone on a USB cable to the Mac (adb reverse): the address is 127.0.0.1 (D103, a)")
    p.add_argument("--phones", default="phone1", help="the phones whose gateway keys go to the Mac, comma-separated")
    p.add_argument("--dry-run", action="store_true", help="everything but writing")
    p.add_argument("--delete", metavar="DRIVE", help="after the meeting: delete <drive>\\pet-secrets")
    a = p.parse_args()
    try:
        if a.delete:
            sys.exit(delete(a.delete, Windows()))
        if not a.drive or not a.client:
            p.error("--drive and --client are needed (or --delete)")
        make(SECRETS, a.drive, [x for x in a.phones.split(",") if x], a.client, a.dry_run, Windows(),
             a.usb_link, a.no_package)
    except Refused as e:
        sys.exit(f"PET: refusing: {e}")


if __name__ == "__main__":
    main()
