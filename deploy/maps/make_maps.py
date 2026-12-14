"""PET (D100; Corrections 3.42, 3.43): ATAK's maps for the S21+, BlueStacks
Air and the demonstration, made on this PC.

M1, ONLINE: the map-source files in deploy/maps/mapsources (USGS Topo, USGS
Imagery, NYS orthoimagery 2022-2024). A device with the internet fetches
the tiles it shows from USGS or NYS ITS; nothing is fetched to make them.

M2, OFFLINE: GeoPackages of USGS The National Map's tiles (public domain),
USGS Topo and USGS Imagery for Syracuse University, the Saratoga Tree
Nursery and the City of Rochester at z10-16, and USGS Topo for New York
State at z6-11 (state lines, towns). Fetched once, within USGS's usage
guidance: one connection, one request at a time, at most two a second, a
User-Agent naming PET, backing off on any error, resumable.

Usage, with this PC's Python (Windows), python -I:
  make_maps.py plan                 the sets and how many tiles each needs
  make_maps.py fetch <work>         fetch the missing tiles into
                                    <work>/tilecache (resumable; USGS only)
  make_maps.py build <work> <out>   from the cache only (no network): the
                                    PET-maps folder <out>, which must not
                                    exist: mapsources/, imagery/<set>/<set>
                                    .gpkg, PET-maps-datapackage.zip (for
                                    BlueStacks Air, D100, e), ATTRIBUTION.txt,
                                    README.txt, SHA256SUMS
  make_maps.py check <out>          check a PET-maps folder: every file
                                    against SHA256SUMS and nothing else in
                                    it; each GeoPackage's structure, tile
                                    counts and tile formats; each map
                                    source; the data package's manifest and
                                    entries. Exits 1 if anything fails.
Its test: deploy/maps/test_make_maps.py (no network).
"""
import hashlib
import http.client
import json
import math
import os
import sqlite3
import sys
import time
import uuid
import xml.dom.minidom
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
MAPSOURCES = os.path.join(HERE, "mapsources")
HOST = "basemap.nationalmap.gov"
SOURCE_HOSTS = (HOST, "orthos.its.ny.gov")  # the only hosts M1 may name
USER_AGENT = "PET-map-prep/1.0 (Syracuse University student project; ATAK offline maps)"
MIN_INTERVAL = 0.5  # seconds between requests: at most two a second
LAYERS = {  # PET's name: (USGS service, the name ATAK shows)
    "Topo": ("USGSTopo", "USGS Topo"),
    "Imagery": ("USGSImageryOnly", "USGS Imagery"),
}
# The nursery: one lookup with the Census Bureau's geocoder, 8 Nov (D100,
# d): "2369 STATE HWY 50, SARATOGA SPRINGS, NY, 12866" at 43.03838 N,
# 73.82295 W (interpolated along Route 50); the box is generous, about
# 8 x 8 km, east to Route 9 and north over Saratoga Spa State Park.
AREAS = [  # (name, title, (south, west, north, east), zmin, zmax, layers)
    ("NY", "New York State", (40.49, -79.77, 45.02, -71.85), 6, 11, ("Topo",)),
    ("SU", "Syracuse University", (43.015, -76.160, 43.050, -76.100), 10, 16, ("Topo", "Imagery")),
    ("Nursery", "Saratoga Tree Nursery", (43.005, -73.865, 43.075, -73.765), 10, 16, ("Topo", "Imagery")),
    ("Rochester", "City of Rochester", (43.100, -77.700, 43.270, -77.530), 10, 16, ("Topo", "Imagery")),
]
HALF = 20037508.342789244  # Web Mercator's half-width, metres
CREDIT_USGS = ("Map services and data available from U.S. Geological Survey, "
               "National Geospatial Program.")
WKT_4326 = ('GEOGCS["WGS 84",DATUM["WGS_1984",SPHEROID["WGS 84",6378137,298.257223563,'
            'AUTHORITY["EPSG","7030"]],AUTHORITY["EPSG","6326"]],PRIMEM["Greenwich",0,'
            'AUTHORITY["EPSG","8901"]],UNIT["degree",0.0174532925199433,AUTHORITY["EPSG","9122"]],'
            'AUTHORITY["EPSG","4326"]]')
WKT_3857 = ('PROJCS["WGS 84 / Pseudo-Mercator",' + WKT_4326 + ',PROJECTION["Mercator_1SP"],'
            'PARAMETER["central_meridian",0],PARAMETER["scale_factor",1],PARAMETER["false_easting",0],'
            'PARAMETER["false_northing",0],UNIT["metre",1,AUTHORITY["EPSG","9001"]],AXIS["Easting",EAST],'
            'AXIS["Northing",NORTH],AUTHORITY["EPSG","3857"]]')
GPKG_APPLICATION_ID = 0x47504B47  # "GPKG"
GPKG_USER_VERSION = 10200  # GeoPackage 1.2
TABLE = "tiles"
PACKAGE = "PET-maps-datapackage.zip"
FIXED_TIME = (2026, 11, 8, 0, 0, 0)


def tile_xy(lat, lon, z):
    """The XYZ (and GeoPackage) tile holding a point: row 0 at the top."""
    n = 2 ** z
    lat = max(min(lat, 85.0511287798), -85.0511287798)
    x = int((lon + 180.0) / 360.0 * n)
    r = math.radians(lat)
    y = int((1.0 - math.asinh(math.tan(r)) / math.pi) / 2.0 * n)
    return min(max(x, 0), n - 1), min(max(y, 0), n - 1)


def tile_range(box, z):
    s, w, n, e = box
    x0, y0 = tile_xy(n, w, z)
    x1, y1 = tile_xy(s, e, z)
    return x0, x1, y0, y1


def tiles(box, zmin, zmax):
    for z in range(zmin, zmax + 1):
        x0, x1, y0, y1 = tile_range(box, z)
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                yield z, x, y


def tile_bounds(z, x, y):
    """A tile's extent in Web Mercator metres: (min_x, min_y, max_x, max_y)."""
    size = 2 * HALF / 2 ** z
    return (-HALF + x * size, HALF - (y + 1) * size, -HALF + (x + 1) * size, HALF - y * size)


def sets():
    """(set name, title, layer, box, zmin, zmax) for each GeoPackage."""
    for name, title, box, zmin, zmax, layers in AREAS:
        for layer in layers:
            yield "PET-%s-%s" % (name, layer), "%s, %s" % (title, LAYERS[layer][1]), layer, box, zmin, zmax


def image_kind(data):
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "png"
    if data.startswith(b"\xff\xd8\xff"):
        return "jpg"
    return None


def cache_path(work, layer, z, x, y):
    return os.path.join(work, "tilecache", LAYERS[layer][0], str(z), str(x), str(y))


def cached(work, layer, z, x, y):
    """The cached tile's bytes, b"" if USGS has none (a recorded 404), or
    None if it is not fetched yet."""
    p = cache_path(work, layer, z, x, y)
    if os.path.exists(p + ".none"):
        return b""
    if os.path.exists(p + ".img"):
        with open(p + ".img", "rb") as f:
            return f.read()
    return None


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def cmd_plan():
    total = 0
    for name, title, layer, box, zmin, zmax in sets():
        counts = [sum(1 for _ in tiles(box, z, z)) for z in range(zmin, zmax + 1)]
        total += sum(counts)
        print("%-22s z%d-%d %6d tiles  (%s)" % (name, zmin, zmax, sum(counts),
              ", ".join("z%d %d" % (zmin + i, c) for i, c in enumerate(counts))))
    print("total %d tiles; at two a second about %.0f minutes" % (total, total / 2 / 60))
    return total


class Fetcher:
    """One HTTPS connection to USGS, one request at a time, at most two a
    second, backing off on errors."""

    def __init__(self):
        self.conn = None
        self.last = 0.0

    def get(self, path):
        wait = self.last + MIN_INTERVAL - time.monotonic()
        if wait > 0:
            time.sleep(wait)
        self.last = time.monotonic()
        if self.conn is None:
            self.conn = http.client.HTTPSConnection(HOST, timeout=30)
        try:
            self.conn.request("GET", path, headers={"User-Agent": USER_AGENT, "Accept": "image/*"})
            r = self.conn.getresponse()
            body = r.read()
            return r.status, r.getheader("Content-Type") or "", r.getheader("Retry-After"), body
        except (OSError, http.client.HTTPException):
            self.conn.close()
            self.conn = None
            raise


def cmd_fetch(work):
    f = Fetcher()
    todo = []
    for name, title, layer, box, zmin, zmax in sets():
        for z, x, y in tiles(box, zmin, zmax):
            if cached(work, layer, z, x, y) is None:
                todo.append((layer, z, x, y))
    todo = sorted(set(todo))
    print("%d tiles to fetch from %s" % (len(todo), HOST), flush=True)
    done = none = 0
    t0 = time.monotonic()
    for i, (layer, z, x, y) in enumerate(todo, 1):
        path = "/arcgis/rest/services/%s/MapServer/tile/%d/%d/%d" % (LAYERS[layer][0], z, y, x)
        delay = 5
        for attempt in range(6):
            try:
                status, ctype, retry, body = f.get(path)
            except (OSError, http.client.HTTPException) as e:
                status, ctype, retry, body = None, "", None, str(e).encode()
            if status == 200 and image_kind(body):
                break
            if status == 404:
                break
            # an error, a refusal or an odd answer: back off, then try again
            wait = int(retry) if retry and retry.isdigit() else delay
            print("  %s %s: HTTP %s %s; waiting %d s" % (layer, (z, x, y), status, ctype, wait), flush=True)
            time.sleep(min(wait, 120))
            delay = min(delay * 2, 120)
        else:
            sys.exit("PET: USGS keeps refusing or failing (last: HTTP %s): stopped; run fetch again later "
                     "(%d fetched this run)" % (status, done))
        p = cache_path(work, layer, z, x, y)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        if status == 404:
            open(p + ".none", "wb").close()
            none += 1
        else:
            with open(p + ".part", "wb") as g:
                g.write(body)
            os.replace(p + ".part", p + ".img")
            done += 1
        if i % 200 == 0 or i == len(todo):
            print("  %d/%d (%d tiles, %d none) after %.0f s" % (i, len(todo), done, none,
                                                                  time.monotonic() - t0), flush=True)
    print("fetched %d tiles; %d answered 404 (no tile there)" % (done, none))


def write_gpkg(path, ident, description, box, zmin, zmax, tile_data):
    """A GeoPackage 1.2 tile set in Web Mercator (EPSG:3857), XYZ rows from
    the top as GeoPackage numbers them. tile_data(z, x, y) gives bytes, or
    b"" for none. Returns {zoom: tiles written}."""
    db = sqlite3.connect(path)
    db.execute("PRAGMA application_id = %d" % GPKG_APPLICATION_ID)
    db.execute("PRAGMA user_version = %d" % GPKG_USER_VERSION)
    db.executescript("""
CREATE TABLE gpkg_spatial_ref_sys (srs_name TEXT NOT NULL, srs_id INTEGER NOT NULL PRIMARY KEY,
  organization TEXT NOT NULL, organization_coordsys_id INTEGER NOT NULL, definition TEXT NOT NULL,
  description TEXT);
CREATE TABLE gpkg_contents (table_name TEXT NOT NULL PRIMARY KEY, data_type TEXT NOT NULL,
  identifier TEXT UNIQUE, description TEXT DEFAULT '',
  last_change DATETIME NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  min_x DOUBLE, min_y DOUBLE, max_x DOUBLE, max_y DOUBLE, srs_id INTEGER,
  CONSTRAINT fk_gc_r_srs_id FOREIGN KEY (srs_id) REFERENCES gpkg_spatial_ref_sys(srs_id));
CREATE TABLE gpkg_tile_matrix_set (table_name TEXT NOT NULL PRIMARY KEY, srs_id INTEGER NOT NULL,
  min_x DOUBLE NOT NULL, min_y DOUBLE NOT NULL, max_x DOUBLE NOT NULL, max_y DOUBLE NOT NULL,
  CONSTRAINT fk_gtms_table_name FOREIGN KEY (table_name) REFERENCES gpkg_contents(table_name),
  CONSTRAINT fk_gtms_srs FOREIGN KEY (srs_id) REFERENCES gpkg_spatial_ref_sys (srs_id));
CREATE TABLE gpkg_tile_matrix (table_name TEXT NOT NULL, zoom_level INTEGER NOT NULL,
  matrix_width INTEGER NOT NULL, matrix_height INTEGER NOT NULL, tile_width INTEGER NOT NULL,
  tile_height INTEGER NOT NULL, pixel_x_size DOUBLE NOT NULL, pixel_y_size DOUBLE NOT NULL,
  CONSTRAINT pk_ttm PRIMARY KEY (table_name, zoom_level),
  CONSTRAINT fk_tmm_table_name FOREIGN KEY (table_name) REFERENCES gpkg_contents(table_name));
CREATE TABLE tiles (id INTEGER PRIMARY KEY AUTOINCREMENT, zoom_level INTEGER NOT NULL,
  tile_column INTEGER NOT NULL, tile_row INTEGER NOT NULL, tile_data BLOB NOT NULL,
  UNIQUE (zoom_level, tile_column, tile_row));
""")
    db.executemany("INSERT INTO gpkg_spatial_ref_sys VALUES (?,?,?,?,?,?)", [
        ("Undefined cartesian SRS", -1, "NONE", -1, "undefined", "undefined cartesian coordinate reference system"),
        ("Undefined geographic SRS", 0, "NONE", 0, "undefined", "undefined geographic coordinate reference system"),
        ("WGS 84 geodetic", 4326, "EPSG", 4326, WKT_4326, "longitude/latitude coordinates in decimal degrees on the WGS 84 spheroid"),
        ("WGS 84 / Pseudo-Mercator", 3857, "EPSG", 3857, WKT_3857, "Web Mercator"),
    ])
    x0, x1, y0, y1 = tile_range(box, zmax)
    b0, b1 = tile_bounds(zmax, x0, y0), tile_bounds(zmax, x1, y1)
    db.execute("INSERT INTO gpkg_contents (table_name, data_type, identifier, description, last_change,"
               " min_x, min_y, max_x, max_y, srs_id) VALUES (?,?,?,?,?,?,?,?,?,?)",
               (TABLE, "tiles", ident, description, "2026-11-08T00:00:00.000Z",
                b0[0], b1[1], b1[2], b0[3], 3857))
    db.execute("INSERT INTO gpkg_tile_matrix_set VALUES (?,?,?,?,?,?)", (TABLE, 3857, -HALF, -HALF, HALF, HALF))
    counts = {}
    for z in range(zmin, zmax + 1):
        n = 2 ** z
        px = 2 * HALF / (256 * n)
        db.execute("INSERT INTO gpkg_tile_matrix VALUES (?,?,?,?,?,?,?,?)", (TABLE, z, n, n, 256, 256, px, px))
        counts[z] = 0
        for _, x, y in tiles(box, z, z):
            data = tile_data(z, x, y)
            if data:
                db.execute("INSERT INTO tiles (zoom_level, tile_column, tile_row, tile_data) VALUES (?,?,?,?)",
                           (z, x, y, sqlite3.Binary(data)))
                counts[z] += 1
    db.commit()
    db.execute("VACUUM")
    db.close()
    return counts


def manifest_text(uid, name, entries):
    from xml.sax.saxutils import quoteattr
    contents = "".join('    <Content ignore="false" zipEntry=%s/>\n' % quoteattr(e) for e in entries)
    return ('<MissionPackageManifest version="2">\n  <Configuration>\n'
            '    <Parameter name="uid" value=%s/>\n    <Parameter name="name" value=%s/>\n'
            '    <Parameter name="onReceiveDelete" value="true"/>\n  </Configuration>\n'
            '  <Contents>\n%s  </Contents>\n</MissionPackageManifest>\n') % (quoteattr(uid), quoteattr(name), contents)


def check_mapsource(path):
    """Problems with an M1 map source, as a list (empty when it is fine)."""
    probs = []
    try:
        e = xml.dom.minidom.parse(path).documentElement
    except Exception as x:  # noqa: BLE001 - any parse error is a problem
        return ["not XML: %s" % x]
    if e.tagName != "customMapSource":
        probs.append("root is %s, not customMapSource" % e.tagName)
    vals = {}
    for n in ("name", "minZoom", "maxZoom", "tileType", "url"):
        el = e.getElementsByTagName(n)
        vals[n] = el[0].firstChild.data.strip() if el and el[0].firstChild else ""
        if not vals[n]:
            probs.append("no %s" % n)
    url = vals.get("url", "")
    if not url.startswith("https://") or url.split("/")[2] not in SOURCE_HOSTS:
        probs.append("its url is not https to %s: %s" % (" or ".join(SOURCE_HOSTS), url))
    if not url.endswith("/tile/{$z}/{$y}/{$x}"):
        probs.append("its url does not end with ArcGIS's /tile/{$z}/{$y}/{$x}")
    return probs


def cmd_build(work, out):
    if os.path.exists(out):
        sys.exit("PET: %s exists: refusing to overwrite it" % out)
    part = out + ".part"
    if os.path.exists(part):
        sys.exit("PET: %s exists, from a build that stopped: delete it first" % part)
    missing = [(name, z, x, y) for name, _, layer, box, zmin, zmax in sets()
               for z, x, y in tiles(box, zmin, zmax) if cached(work, layer, z, x, y) is None]
    if missing:
        sys.exit("PET: %d tiles are not fetched yet (first: %s): run fetch first" % (len(missing), missing[0]))
    os.makedirs(os.path.join(part, "mapsources"))
    sources = sorted(f for f in os.listdir(MAPSOURCES) if f.endswith(".xml"))
    for f in sources:
        probs = check_mapsource(os.path.join(MAPSOURCES, f))
        if probs:
            sys.exit("PET: %s: %s" % (f, "; ".join(probs)))
        with open(os.path.join(MAPSOURCES, f), "rb") as a, open(os.path.join(part, "mapsources", f), "wb") as b:
            b.write(a.read())
    summary = []
    for name, title, layer, box, zmin, zmax in sets():
        d = os.path.join(part, "imagery", name)
        os.makedirs(d)
        counts = write_gpkg(os.path.join(d, name + ".gpkg"), "PET " + title, CREDIT_USGS, box, zmin, zmax,
                            lambda z, x, y, layer=layer: cached(work, layer, z, x, y))
        summary.append((name, title, zmin, zmax, sum(counts.values()), os.path.getsize(os.path.join(d, name + ".gpkg"))))
    with open(os.path.join(part, "ATTRIBUTION.txt"), "w", encoding="ascii", newline="\r\n") as g:
        g.write(attribution_text())
    with open(os.path.join(part, "README.txt"), "w", encoding="ascii", newline="\r\n") as g:
        g.write(readme_text(summary, sources))
    # the data package (D100, e): every map source and GeoPackage, for
    # BlueStacks Air's import, the same path as its connection package
    entries = ["mapsources/" + f for f in sources] + ["imagery/%s/%s.gpkg" % (s[0], s[0]) for s in summary]
    uid = str(uuid.uuid5(uuid.NAMESPACE_URL, "pet-maps-datapackage:2026-11-08"))
    with zipfile.ZipFile(os.path.join(part, PACKAGE + ".part"), "w", allowZip64=True) as z:
        def put(arcname, data, kind):
            info = zipfile.ZipInfo(arcname, FIXED_TIME)
            info.compress_type = kind
            info.external_attr = 0o644 << 16
            z.writestr(info, data)
        put("MANIFEST/manifest.xml", manifest_text(uid, "PET maps", entries).encode("ascii"), zipfile.ZIP_DEFLATED)
        for e in entries:
            with open(os.path.join(part, *e.split("/")), "rb") as f:
                put(e, f.read(), zipfile.ZIP_DEFLATED if e.endswith(".xml") else zipfile.ZIP_STORED)
    os.replace(os.path.join(part, PACKAGE + ".part"), os.path.join(part, PACKAGE))
    files = []
    for root, _, names in os.walk(part):
        for n in names:
            files.append(os.path.relpath(os.path.join(root, n), part).replace(os.sep, "/"))
    with open(os.path.join(part, "SHA256SUMS"), "w", encoding="ascii", newline="\n") as g:
        for f in sorted(files):
            g.write("%s  %s\n" % (sha256(os.path.join(part, *f.split("/"))), f))
    os.replace(part, out)
    for s in summary:
        print("%-22s z%d-%d %6d tiles %8.1f MB  %s" % (s[0], s[2], s[3], s[4], s[5] / 1e6, s[1]))
    print("built %s (data package uid %s)" % (out, uid))


def attribution_text():
    return (
        "PET maps: the sources and their credit (D100; Corrections 3.43)\n\n"
        "USGS The National Map: USGS Topo and USGS Imagery (USGSTopo and\n"
        "USGSImageryOnly at basemap.nationalmap.gov): the GeoPackages in\n"
        "imagery/ and two of the map sources. Public domain: \"Map services and\n"
        "data downloaded from The National Map are free and in the public\n"
        "domain.\" Credit, as USGS asks:\n  " + CREDIT_USGS + "\n"
        "USGS Imagery's source: USDA's National Agriculture Imagery Program\n"
        "(NAIP). The services' own credits: USGS The National Map (National\n"
        "Boundaries Dataset, 3DEP, GNIS, NHD, NLCD, National Structures and\n"
        "Transportation Datasets); U.S. Census Bureau TIGER/Line; USFS roads;\n"
        "Natural Earth; USDA (orthoimagery).\n\n"
        "NYS orthoimagery 2022, 2023 and 2024 (orthos.its.ny.gov): three map\n"
        "sources only, viewed online by a device with the internet; no tile\n"
        "of it is in this folder. Credit: NYS ITS Geospatial Services.\n"
        "Available at no cost, provided as is, without warranty.\n")


def readme_text(summary, sources):
    lines = [
        "PET MAPS FOR ATAK, made on 8 Nov 2026 (D100, D101; Corrections 3.43)",
        "",
        "No secret is in this folder. Check it first: make_maps.py check, or",
        "sha256sum -c SHA256SUMS. Credits: ATTRIBUTION.txt.",
        "",
        "mapsources/  ONLINE map sources (M1). ATAK fetches the tiles it shows",
        "             from USGS or NYS ITS, so a device needs the internet:",
    ]
    lines += ["               %s" % s for s in sources]
    lines += [
        "imagery/     OFFLINE GeoPackages of USGS tiles (M2): no internet",
        "             needed. Each in its own folder, as ATAK wants:",
    ]
    for name, title, zmin, zmax, n, size in summary:
        lines.append("               %-21s z%d-%d %6d tiles %6.1f MB  %s" % (name + ".gpkg", zmin, zmax, n, size / 1e6, title))
    lines += [
        PACKAGE + "  every file above in one ATAK data package,",
        "             for BlueStacks Air (D100, e).",
        "",
        "THE S21+ (a phone step: announced first): deploy/maps/push_maps.py, or",
        "  adb push each map source into /sdcard/atak/imagery/mobile/mapsources/",
        "  and each imagery/<set>/ folder into /sdcard/atak/imagery/; then",
        "  restart ATAK. Nothing goes to Download.",
        "BLUESTACKS AIR (at the meeting): BlueStacks' Media Manager, Import From",
        "  Mac, the data package; ATAK's Import Manager, Local SD, the package.",
        "  The maps hold no secret, so nothing is deleted after this import",
        "  (D101: D97's deletion rule is for secrets). If ATAK uses the maps in",
        "  place, its unpacked folder (atak/tools/datapackage/files/<uid>/)",
        "  must stay.",
        "THE NURSERY: one Census Bureau geocoder lookup of 2369 Route 50,",
        "  Saratoga Springs, NY 12866: 43.03838 N, 73.82295 W; the box around it",
        "  is about 8 x 8 km.",
    ]
    return "\n".join(lines) + "\n"


def cmd_check(out):
    passed = failed = 0

    def report(cond, what):
        nonlocal passed, failed
        if cond:
            passed += 1
            print("PASS " + what)
        else:
            failed += 1
            print("FAIL " + what)

    listed = {}
    with open(os.path.join(out, "SHA256SUMS"), encoding="ascii") as f:
        for line in f:
            h, name = line.rstrip("\n").split("  ", 1)
            listed[name] = h
    present = set()
    for root, _, names in os.walk(out):
        for n in names:
            present.add(os.path.relpath(os.path.join(root, n), out).replace(os.sep, "/"))
    bad = [n for n, h in listed.items() if n not in present or sha256(os.path.join(out, *n.split("/"))) != h]
    report(not bad, "every file matches SHA256SUMS (%d files)%s" % (len(listed), ": " + ", ".join(bad) if bad else ""))
    extra = sorted(present - set(listed) - {"SHA256SUMS"})
    report(not extra, "nothing else in the folder" + (": " + ", ".join(extra) if extra else ""))
    sources = sorted(n for n in listed if n.startswith("mapsources/"))
    for n in sources:
        probs = check_mapsource(os.path.join(out, *n.split("/")))
        report(not probs, "%s: a customMapSource, https to an allowed host%s" % (n, ": " + "; ".join(probs) if probs else ""))
    gpkgs = []
    for name, title, layer, box, zmin, zmax in sets():
        rel = "imagery/%s/%s.gpkg" % (name, name)
        gpkgs.append(rel)
        p = os.path.join(out, *rel.split("/"))
        if not os.path.exists(p):
            report(False, rel + " is there")
            continue
        db = sqlite3.connect("file:%s?mode=ro" % p.replace("\\", "/"), uri=True)
        app = db.execute("PRAGMA application_id").fetchone()[0]
        ver = db.execute("PRAGMA user_version").fetchone()[0]
        integ = db.execute("PRAGMA integrity_check").fetchone()[0]
        tabs = {r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        need = {"gpkg_spatial_ref_sys", "gpkg_contents", "gpkg_tile_matrix_set", "gpkg_tile_matrix", TABLE}
        srs = {r[0] for r in db.execute("SELECT srs_id FROM gpkg_spatial_ref_sys")}
        contents = db.execute("SELECT data_type, srs_id FROM gpkg_contents WHERE table_name=?", (TABLE,)).fetchone()
        tms = db.execute("SELECT srs_id, min_x, min_y, max_x, max_y FROM gpkg_tile_matrix_set").fetchone()
        report(app == GPKG_APPLICATION_ID and ver == GPKG_USER_VERSION and integ == "ok" and need <= tabs
               and {-1, 0, 4326, 3857} <= srs and contents == ("tiles", 3857)
               and tms[0] == 3857 and abs(tms[1] + HALF) < 1e-3 and abs(tms[4] - HALF) < 1e-3,
               "%s: a GeoPackage 1.2 tile set in EPSG:3857, integrity ok" % rel)
        mats = db.execute("SELECT zoom_level, matrix_width, matrix_height, tile_width, pixel_x_size "
                          "FROM gpkg_tile_matrix ORDER BY zoom_level").fetchall()
        report([m[0] for m in mats] == list(range(zmin, zmax + 1))
               and all(m[1] == m[2] == 2 ** m[0] and m[3] == 256 and abs(m[4] - 2 * HALF / (256 * 2 ** m[0])) < 1e-6
                       for m in mats), "%s: tile matrices z%d-%d, 256 px, the world's grid" % (rel, zmin, zmax))
        expect = {}
        for z, x, y in tiles(box, zmin, zmax):
            expect[(z, x, y)] = True
        rows = db.execute("SELECT zoom_level, tile_column, tile_row, tile_data FROM tiles").fetchall()
        outside = [r[:3] for r in rows if (r[0], r[1], r[2]) not in expect]
        kinds = {}
        odd = 0
        for r in rows:
            k = image_kind(r[3])
            kinds[k] = kinds.get(k, 0) + 1
            odd += k is None
        report(not outside and odd == 0 and rows,
               "%s: %d tiles of %d in its box, none outside it, all images (%s)" % (
                   rel, len(rows), len(expect), ", ".join("%s %d" % (k, v) for k, v in sorted(kinds.items(), key=str))))
        db.close()
    p = os.path.join(out, PACKAGE)
    with zipfile.ZipFile(p) as z:
        names = sorted(z.namelist())
        m = xml.dom.minidom.parseString(z.read("MANIFEST/manifest.xml"))
        entries = sorted(c.getAttribute("zipEntry") for c in m.getElementsByTagName("Content"))
        params = {e.getAttribute("name"): e.getAttribute("value") for e in m.getElementsByTagName("Parameter")}
        report(entries == sorted(sources + gpkgs) and names == sorted(entries + ["MANIFEST/manifest.xml"]),
               "%s: the manifest lists exactly every map source and GeoPackage" % PACKAGE)
        report(params.get("name") == "PET maps" and bool(params.get("uid")) and params.get("onReceiveDelete") == "true",
               "%s: name %s, uid %s, onReceiveDelete %s" % (PACKAGE, params.get("name"), params.get("uid"),
                                                          params.get("onReceiveDelete")))
        same = all(e in names and hashlib.sha256(z.read(e)).hexdigest() == listed.get(e) for e in entries)
        report(same, "%s: each entry is byte-identical to the folder's file" % PACKAGE)
        report(z.testzip() is None, "%s: every entry's CRC good" % PACKAGE)
    print("%d PASS, %d FAIL" % (passed, failed))
    return failed == 0


def main(argv):
    if len(argv) >= 1 and argv[0] == "plan":
        cmd_plan()
    elif len(argv) == 2 and argv[0] == "fetch":
        cmd_fetch(argv[1])
    elif len(argv) == 3 and argv[0] == "build":
        cmd_build(argv[1], argv[2])
    elif len(argv) == 2 and argv[0] == "check":
        sys.exit(0 if cmd_check(argv[1]) else 1)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    sys.dont_write_bytecode = True
    main(sys.argv[1:])
