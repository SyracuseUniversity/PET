"""PET (D115, 2): the Windows kit, PET-win-kit, assembled on this PC.

  PET-win-kit/
    PET.cmd, pet-win.ps1          the one entry point and the Windows side
                                  (CRLF, for cmd.exe and Windows PowerShell)
    1. Start the servers.cmd, 2. Connect the phone.cmd,
    2. Connect BlueStacks.cmd, 3. End the demonstration.cmd
                                  each demonstration's double-click files
    README.txt                    README-for-Windows.txt
    linux/pet-wsl.sh              the Linux side, run in the kit's own WSL
                                  distribution (LF)
    deploy/                       the repo's deploy files the Mac kit
                                  carries, with hosts/win.env in place of
                                  mac.env (LF)
    files/ubuntu-24.04.5-wsl-amd64.wsl
                                  Ubuntu's WSL image (releases.ubuntu.com,
                                  approved for it alone: D115, answers 1),
                                  by Ubuntu's own SHA256SUMS
    files/debs/docker/, files/debs/ubuntu/
                                  Docker Engine 29.9.0's five packages
                                  (download.docker.com) and the eight
                                  Ubuntu packages a fresh 24.04.5 lacks for
                                  them (snapshot.ubuntu.com, 10 Oct 2026)
    images/                       the Mac kit's base images and its amd64
                                  ledger images, as that kit records them
    tak-packages/                 the Mac kit's own copy (D76, 4)
    SHA256SUMS                    every other file

Everything is read from where it was checked: the downloads in
PET-workspace\\downloads\\PET_winkit_downloads (each against its
SHA256SUMS; D118: beside the repository, outside git), the images and
tak-packages in the Mac kit (against that kit's SHA256SUMS). The output is
written fresh (refused if it exists, unless --replace), then read back.

  python -I deploy\\winkit\\make_win_kit.py [--replace]
"""
import argparse
import hashlib
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
PET_WORKSPACE = os.path.join(os.path.dirname(REPO), "PET-workspace")  # D118
DL = os.path.join(PET_WORKSPACE, "downloads", "PET_winkit_downloads")
MAC_KIT = os.path.join(PET_WORKSPACE, "kits", "PET_mac_kit_2026-11-14", "PET-mac-kit")
OUT_PARENT = os.path.join(PET_WORKSPACE, "kits", "PET_win_kit_2026-11-15")
OUT = os.path.join(OUT_PARENT, "PET-win-kit")
UBUNTU = "ubuntu-24.04.5-wsl-amd64.wsl"
UBUNTU_SHA = "bb415d824822c4b878125729af451a5d18fb13d1cf5cbed9a7393ad64ac6039e"
CRLF = {"PET.cmd": "PET.cmd", "pet-win.ps1": "pet-win.ps1",
        "1. Start the servers.cmd": "1. Start the servers.cmd",
        "2. Connect the phone.cmd": "2. Connect the phone.cmd",
        "2. Connect BlueStacks.cmd": "2. Connect BlueStacks.cmd",
        "3. End the demonstration.cmd": "3. End the demonstration.cmd",
        "README-for-Windows.txt": "README.txt"}


class Refused(Exception):
    pass


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def sums(folder):
    out = {}
    with open(os.path.join(folder, "SHA256SUMS"), encoding="utf-8") as f:
        for line in f:
            m = re.match(r"^([0-9a-f]{64})  (.+)$", line.rstrip("\n"))
            if m:
                out[m.group(2)] = m.group(1)
    return out


def checked(folder, rel, table):
    p = os.path.join(folder, *rel.split("/"))
    if rel not in table or sha256(p) != table[rel]:
        raise Refused(f"{p} does not match its SHA256SUMS")
    return p


def text(path, eol):
    data = open(path, "rb").read()
    if b"\0" in data:
        raise Refused(f"{path} is not text")
    data = data.replace(b"\r\n", b"\n")
    try:
        data.decode("ascii")
    except UnicodeDecodeError:
        raise Refused(f"{path} is not ASCII")
    return data.replace(b"\n", b"\r\n") if eol == "crlf" else data


def build(replace):
    if os.path.exists(OUT):
        if not replace:
            raise Refused(f"{OUT} exists: --replace to build it again")
        shutil.rmtree(OUT)
    plan = {}  # kit path -> bytes, or ("copy", source)
    for src, dst in CRLF.items():
        plan[dst] = text(os.path.join(HERE, src), "crlf")
    plan["linux/pet-wsl.sh"] = text(os.path.join(HERE, "linux", "pet-wsl.sh"), "lf")
    mac = sums(MAC_KIT)
    for rel in sorted(r for r in mac if r.startswith("deploy/")):
        if rel == "deploy/hosts/mac.env":
            continue
        plan[rel] = text(os.path.join(REPO, *rel.split("/")), "lf")
    plan["deploy/hosts/win.env"] = text(os.path.join(REPO, "deploy", "hosts", "win.env"), "lf")
    ub = os.path.join(DL, "ubuntu", UBUNTU)
    if sha256(ub) != UBUNTU_SHA:
        raise Refused(f"{ub} is not Ubuntu's 24.04.5 WSL image")
    ubsums = open(os.path.join(DL, "ubuntu", "SHA256SUMS"), encoding="ascii").read()
    if f"{UBUNTU_SHA} *{UBUNTU}" not in ubsums:
        raise Refused("Ubuntu's own SHA256SUMS does not list the image's SHA-256")
    plan[f"files/{UBUNTU}"] = ("copy", ub)
    debs = sums(os.path.join(DL, "debs"))
    if len(debs) != 13:
        raise Refused(f"{len(debs)} .deb files listed, not 13")
    for rel in sorted(debs):
        plan["files/debs/" + rel[2:] if rel.startswith("./") else "files/debs/" + rel] = ("copy", checked(os.path.join(DL, "debs"), rel, debs))
    for rel in ("images/images.txt", "images/eclipse-temurin.tar", "images/postgres.tar",
                "images/pet-chain-eca745f-amd64.tar", "images/pet-gateway-eca745f-amd64.tar"):
        plan[rel] = ("copy", checked(MAC_KIT, rel, mac))
    ledger = open(checked(MAC_KIT, "images/ledger-images.txt", mac), "rb").read().decode("ascii")
    plan["images/ledger-images.txt"] = "".join(
        l + "\n" for l in ledger.splitlines() if l.startswith("#") or l.split(" ")[0].endswith("-amd64")).encode("ascii")
    for rel in sorted(r for r in mac if r.startswith("tak-packages/")):
        plan[rel] = ("copy", checked(MAC_KIT, rel, mac))
    os.makedirs(OUT)
    lines = []
    for rel in sorted(plan):
        dst = os.path.join(OUT, *rel.split("/"))
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        v = plan[rel]
        if isinstance(v, tuple):
            shutil.copyfile(v[1], dst)
        else:
            with open(dst, "wb") as f:
                f.write(v)
        lines.append(f"{sha256(dst)}  {rel}\n")
    with open(os.path.join(OUT, "SHA256SUMS"), "w", encoding="ascii", newline="\n") as f:
        f.writelines(lines)
    # read back
    table = sums(OUT)
    for rel, h in table.items():
        if sha256(os.path.join(OUT, *rel.split("/"))) != h:
            raise Refused(f"{rel} did not read back")
    n = sum(len(fs) for _, _, fs in os.walk(OUT))
    size = sum(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(OUT) for f in fs)
    print(f"ok   {OUT}: {n} files ({len(table)} in SHA256SUMS), {size:,} bytes; each read back")


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--replace", action="store_true")
    a = p.parse_args()
    try:
        build(a.replace)
    except Refused as e:
        sys.exit(f"PET: refusing: {e}")


if __name__ == "__main__":
    main()
