"""PET (D100): make_maps.py with no network: its tile arithmetic against
known tiles, and build and check against a made-up tile cache in a
temporary folder (tiny PNG and JPEG stand-ins, one tile answered 404), with
the real map sources. Then three faults, each of which check must catch.
One PASS or FAIL per line; exits 1 if any fails.
Run with this PC's Python (Windows), python -I.
"""
import contextlib
import io
import os
import sqlite3
import sys
import tempfile
import zipfile

sys.dont_write_bytecode = True  # no __pycache__ beside the script
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_maps as m  # noqa: E402

passed = failed = 0
PNG = b"\x89PNG\r\n\x1a\n" + b"\0" * 24
JPG = b"\xff\xd8\xff\xe0" + b"\0" * 24


def check(cond, what):
    global passed, failed
    if cond:
        passed += 1
        print("PASS " + what)
    else:
        failed += 1
        print("FAIL " + what)


def quiet(f, *a):
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        try:
            r = f(*a)
        except SystemExit as e:
            return ("exit", e.code, buf.getvalue())
    return ("ok", r, buf.getvalue())


# Tile arithmetic: Hendricks Chapel (43.0371 N, 76.1352 W, a public place)
# and the origin's tiles, worked by hand from the standard formulas.
check(m.tile_xy(0.0, 0.0, 1) == (1, 1) and m.tile_xy(85.0, -180.0, 3) == (0, 0),
      "tile_xy: the equator's and the north-west corner's tiles")
x, y = m.tile_xy(43.0371, -76.1352, 16)
check((x, y) == (18908, 24071), "tile_xy: Hendricks Chapel at z16 is 18908/24071 (got %d/%d)" % (x, y))
b = m.tile_bounds(16, x, y)
lon0 = b[0] / m.HALF * 180
check(lon0 <= -76.1352 <= b[2] / m.HALF * 180 and abs((b[2] - b[0]) - 2 * m.HALF / 2 ** 16) < 1e-6,
      "tile_bounds: the chapel's tile spans its longitude, 611.5 m wide")
check(sum(1 for _ in m.tiles((43.0, -76.2, 43.1, -76.1), 10, 10)) >= 1, "tiles: a box yields its tiles")
check(all(not m.check_mapsource(os.path.join(m.MAPSOURCES, f)) for f in os.listdir(m.MAPSOURCES)),
      "the five map sources pass check_mapsource")

with tempfile.TemporaryDirectory() as t:
    bad_src = os.path.join(t, "bad.xml")
    with open(bad_src, "w") as f:
        f.write('<customMapSource><name>x</name><minZoom>0</minZoom><maxZoom>16</maxZoom><tileType>png'
                '</tileType><url>http://tile.openstreetmap.org/{$z}/{$x}/{$y}.png</url></customMapSource>')
    check(m.check_mapsource(bad_src), "check_mapsource refuses http, another host and another URL shape")

    # A small version of the sets: patch AREAS so the fake cache stays tiny.
    m.AREAS = [("SU", "Syracuse University", (43.030, -76.140, 43.040, -76.130), 14, 15, ("Topo", "Imagery")),
               ("NY", "New York State", (42.9, -76.3, 43.2, -75.9), 9, 10, ("Topo",))]
    work = os.path.join(t, "work")
    gone = None
    for name, title, layer, box, zmin, zmax in m.sets():
        for z, tx, ty in m.tiles(box, zmin, zmax):
            p = m.cache_path(work, layer, z, tx, ty)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            if gone is None and layer == "Imagery":
                gone = (z, tx, ty)
                open(p + ".none", "wb").close()  # USGS answered 404
            else:
                with open(p + ".img", "wb") as f:
                    f.write(PNG if layer == "Topo" else JPG)
    out = os.path.join(t, "PET-maps")
    r = quiet(m.cmd_build, work, out)
    check(r[0] == "ok" and os.path.isdir(out), "build: the folder made from the cache alone")
    r = quiet(m.cmd_check, out)
    check(r[0] == "ok" and r[1] is True and "\nFAIL " not in "\n" + r[2], "check: every check passes on the fresh build"
          + "".join("\n     " + ln for ln in r[2].splitlines() if ln.startswith("FAIL")))
    gp = os.path.join(out, "imagery", "PET-SU-Imagery", "PET-SU-Imagery.gpkg")
    db = sqlite3.connect(gp)
    n = db.execute("SELECT count(*) FROM tiles").fetchone()[0]
    want = sum(1 for _ in m.tiles(m.AREAS[0][2], 14, 15)) - 1
    check(n == want, "the 404 tile is left out of the GeoPackage (%d of %d+1)" % (n, want))
    row = db.execute("SELECT min_x, max_y FROM gpkg_contents").fetchone()
    x0, x1, y0, y1 = m.tile_range(m.AREAS[0][2], 15)
    check(abs(row[0] - m.tile_bounds(15, x0, y0)[0]) < 1e-6 and abs(row[1] - m.tile_bounds(15, x0, y0)[3]) < 1e-6,
          "gpkg_contents' bounds are the box's tile extent in EPSG:3857")
    db.close()
    r = quiet(m.cmd_build, work, out)
    check(r[0] == "exit" and "refusing" in str(r[1]), "build refuses an existing folder")
    os.remove(m.cache_path(work, "Topo", 14, *m.tile_xy(43.035, -76.135, 14)) + ".img")
    r = quiet(m.cmd_build, work, out + "2")
    check(r[0] == "exit" and "not fetched" in str(r[1]), "build refuses while a tile is not fetched")

    # Faults check must catch.
    with open(os.path.join(out, "README.txt"), "a") as f:
        f.write("changed\n")
    r = quiet(m.cmd_check, out)
    check(r[1] is False and "FAIL every file matches" in r[2], "check catches a changed file")
    with open(os.path.join(out, "README.txt"), "rb") as f:
        data = f.read()
    with open(os.path.join(out, "README.txt"), "wb") as f:
        f.write(data[: -len(b"changed\n")])
    with open(os.path.join(out, "extra.txt"), "w") as f:
        f.write("x")
    r = quiet(m.cmd_check, out)
    check(r[1] is False and "FAIL nothing else" in r[2], "check catches a file not in SHA256SUMS")
    os.remove(os.path.join(out, "extra.txt"))
    pk = os.path.join(out, m.PACKAGE)
    with zipfile.ZipFile(pk) as z:
        items = [(i, z.read(i.filename)) for i in z.infolist()]
    with zipfile.ZipFile(pk, "w") as z:
        for i, d in items:
            if not i.filename.endswith("USGS-Topo.xml"):
                z.writestr(i, d)
    r = quiet(m.cmd_check, out)
    check(r[1] is False and "FAIL %s: the manifest lists" % m.PACKAGE in r[2],
          "check catches a data package missing an entry")

print("%d PASS, %d FAIL" % (passed, failed))
sys.exit(1 if failed else 0)
