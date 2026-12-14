"""PET (D101; Corrections 3.45): put the PET-maps folder's map sources (M1)
and GeoPackages (M2) on a phone over adb, straight into ATAK's folders, so
nothing is left in Download. A PHONE STEP: announce it first.

Usage, with this PC's Python (Windows), python -I:
  push_maps.py <PET-maps folder> <device serial> [--dry-run]

First it checks the folder against its SHA256SUMS (make_maps.py check is
the full check), that exactly that device is attached, and that ATAK's
imagery folder exists on it. Then, for each file: if the phone already has
it with the same SHA-256, it is left; otherwise it is pushed and its
SHA-256 read back on the phone and compared. It deletes nothing, on the
phone or here. --dry-run reads the folder and prints what it would do,
with no adb call at all. Then restart ATAK.
  mapsources/<x>.xml      -> /sdcard/atak/imagery/mobile/mapsources/<x>.xml
  imagery/<set>/<set>.gpkg -> /sdcard/atak/imagery/<set>/<set>.gpkg
"""
import hashlib
import os
import subprocess
import sys

ADB = os.path.expandvars(r"%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe")
ROOT = "/sdcard/atak/imagery"


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def plan(folder):
    """[(local path, remote path, sha256)] from the folder's SHA256SUMS,
    each file checked against it first."""
    listed = {}
    with open(os.path.join(folder, "SHA256SUMS"), encoding="ascii") as f:
        for line in f:
            h, name = line.rstrip("\n").split("  ", 1)
            listed[name] = h
    out = []
    for name, h in sorted(listed.items()):
        parts = name.split("/")
        if parts[0] == "mapsources" and len(parts) == 2 and name.endswith(".xml"):
            remote = "%s/mobile/mapsources/%s" % (ROOT, parts[1])
        elif parts[0] == "imagery" and len(parts) == 3 and name.endswith(".gpkg"):
            remote = "%s/%s/%s" % (ROOT, parts[1], parts[2])
        else:
            continue  # README, ATTRIBUTION, the data package: not for the phone's folders
        local = os.path.join(folder, *parts)
        if sha256(local) != h:
            sys.exit("PET: %s differs from SHA256SUMS: refusing" % name)
        out.append((local, remote, h))
    if not out:
        sys.exit("PET: no map source or GeoPackage listed in %s" % folder)
    return out


def adb(serial, *args, check=True):
    r = subprocess.run([ADB, "-s", serial] + list(args), capture_output=True, text=True)
    if check and r.returncode != 0:
        sys.exit("PET: adb %s failed: %s" % (" ".join(args), (r.stderr or r.stdout).strip()))
    return r.stdout


def remote_sha(serial, remote):
    out = adb(serial, "shell", "sha256sum '%s' 2>/dev/null" % remote, check=False).split()
    return out[0] if out and len(out[0]) == 64 else None


def main(argv):
    if len(argv) not in (2, 3) or (len(argv) == 3 and argv[2] != "--dry-run"):
        sys.exit(__doc__)
    folder, serial = argv[0], argv[1]
    dry = len(argv) == 3
    files = plan(folder)
    total = sum(os.path.getsize(f[0]) for f in files)
    print("%d files, %.1f MB, from %s (each matches SHA256SUMS)" % (len(files), total / 1e6, folder))
    if dry:
        for local, remote, h in files:
            print("would push %s -> %s (%s...)" % (os.path.relpath(local, folder), remote, h[:12]))
        print("dry run: no adb call made")
        return
    devices = [l.split()[0] for l in subprocess.run([ADB, "devices"], capture_output=True, text=True)
               .stdout.splitlines()[1:] if l.strip().endswith("device")]
    if devices != [serial]:
        sys.exit("PET: attached devices are %s, not exactly %s: refusing" % (devices, serial))
    if adb(serial, "shell", "[ -d %s ] && echo yes" % ROOT, check=False).strip() != "yes":
        sys.exit("PET: no %s on the phone (has ATAK run?): refusing" % ROOT)
    pushed = kept = 0
    for local, remote, h in files:
        if remote_sha(serial, remote) == h:
            print("kept   %s (already there, same SHA-256)" % remote)
            kept += 1
            continue
        adb(serial, "push", local, remote)
        got = remote_sha(serial, remote)
        if got != h:
            sys.exit("PET: %s on the phone has SHA-256 %s, not %s: stopped" % (remote, got, h))
        print("pushed %s (SHA-256 checked on the phone)" % remote)
        pushed += 1
    print("done: %d pushed, %d already there; now restart ATAK" % (pushed, kept))


if __name__ == "__main__":
    main(sys.argv[1:])
