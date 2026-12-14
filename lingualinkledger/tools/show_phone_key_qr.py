"""Shows one phone's gateway key as a QR code on this PC's screen (D85, a).

Runs ShowPhoneKeyQr.java with the JDK's source launcher (compiled in
memory: no class file is written) and ZXing core 3.5.4 from Gradle's cache,
after checking that jar's SHA-256 against the one recorded in Handoff 1
(V1.7). The key is read from the secrets file and shown only in a window,
never printed or saved.

  python -I lingualinkledger\\tools\\show_phone_key_qr.py phone1
  python -I lingualinkledger\\tools\\show_phone_key_qr.py phone1 --secrets <secrets.env>
  python -I lingualinkledger\\tools\\show_phone_key_qr.py --self-test
"""
import argparse
import glob
import hashlib
import os
import subprocess
import sys

ZXING_SHA256 = "71de5d89341b5fcf5dd89da7f44e84d825d0e084cdf3ec77c9abe26b0f0ceb13"
ZXING_GLOB = os.path.join(os.path.expanduser("~"), ".gradle", "caches", "modules-2", "files-2.1",
                          "com.google.zxing", "core", "3.5.4", "*", "core-3.5.4.jar")
# D118: this PC's secrets moved beside the repository, outside git.
DEFAULT_SECRETS = r"C:\atak-civ-sdk\PET-secrets\PET_demo_secrets\secrets.env"
DEFAULT_JAVA_HOME = os.path.join(os.path.expanduser("~"), ".jdks", "jbr-21.0.11")


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 16), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("phone", nargs="?", help="the phone's name in PET_GATEWAY_PHONE_KEYS, e.g. phone1")
    p.add_argument("--secrets", default=DEFAULT_SECRETS)
    p.add_argument("--self-test", action="store_true")
    a = p.parse_args()
    if not a.self_test and not a.phone:
        p.error("name the phone, or give --self-test")

    jars = [j for j in glob.glob(ZXING_GLOB) if sha256(j) == ZXING_SHA256]
    if not jars:
        sys.exit("ZXing core 3.5.4 with SHA-256 %s is not in Gradle's cache: build the plugin first" % ZXING_SHA256)
    java_home = os.environ.get("JAVA_HOME") or DEFAULT_JAVA_HOME
    java = os.path.join(java_home, "bin", "java.exe" if os.name == "nt" else "java")
    if not os.path.isfile(java):
        sys.exit("no java at %s: set JAVA_HOME" % java)
    tool = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ShowPhoneKeyQr.java")
    args = ["--self-test"] if a.self_test else [a.phone, a.secrets]
    sys.exit(subprocess.call([java, "-cp", jars[0], tool] + args))


if __name__ == "__main__":
    main()
