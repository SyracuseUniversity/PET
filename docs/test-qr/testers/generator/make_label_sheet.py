"""PET (D106): a printable sheet of one simulated label set's cards, the
standard library only.

  python -I make_label_sheet.py <set folder> <out.pdf> <title> [<layout.txt>]

Each card (png\\<ref>.png, as MakeTesterQr.java drew it: 8-bit RGB) goes
into the PDF unchanged, its PNG data in a Flate stream with the PNG
predictor, so nothing is resampled; six to a US Letter page, 2.83 in wide
(the code about 1.74 in). The optional layout file gives each page's cards
as fractions of the page, for checking a rendered page with the app's own
reader (ProveLabels pages)."""
import datetime
import json
import os
import struct
import sys
import zlib

PAGE_W, PAGE_H = 612, 792
CARD_W = 204.0
COLS, ROWS = 2, 3
GAP_X, GAP_Y = 18.0, 12.0
GRID_TOP = 744.0
FOOTER = ("SIMULATED - NOT REAL NURSERY LABELS. Print at actual size (100%), not "
          "'fit to page'; cut along each card's frame.")


def png(path):
    """(width, height, IDAT bytes) of an 8-bit RGB, non-interlaced PNG."""
    data = open(path, "rb").read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        sys.exit("%s: not a PNG" % path)
    pos, idat, w = 8, b"", None
    while pos < len(data):
        n, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + n]
        if kind == b"IHDR":
            w, h, depth, colour, _, _, interlace = struct.unpack(">IIBBBBB", body)
            if depth != 8 or colour != 2 or interlace != 0:
                sys.exit("%s: not 8-bit RGB, non-interlaced" % path)
        elif kind == b"IDAT":
            idat += body
        elif kind == b"IEND":
            break
        pos += 12 + n
    return w, h, idat


def esc(text):
    return text.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")


def main(folder, out, title, layout=None):
    m = [f for f in os.listdir(folder) if f.startswith("PET_Test_QR_Manifest_")]
    manifest = json.load(open(os.path.join(folder, m[0]), encoding="utf-8"))
    cards = manifest["codes"]
    per = COLS * ROWS
    pages = [cards[i:i + per] for i in range(0, len(cards), per)]
    objs = []

    def add(body):
        objs.append(body)
        return len(objs)
    cat, tree = add(None), add(None)
    f1 = add("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")
    f2 = add("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>")
    kids, lay = [], []
    for pn, group in enumerate(pages, 1):
        xobjs, ops = {}, []
        ops.append("BT /F2 12 Tf 72 762 Td (%s) Tj ET" % esc(title))
        ops.append("q 0.35 g BT /F1 8 Tf 72 750 Td (%s) Tj ET Q" % esc(
            "%s, %s. Made by MakeTesterQr.java (ZXing core 3.5.4); each read and accepted by the "
            "app's own reader." % (manifest["person"], manifest["species"])))
        ops.append("q 0.35 g BT /F1 8 Tf 72 40 Td (%s) Tj ET Q" % esc(FOOTER))
        ops.append("q 0.35 g BT /F1 8 Tf 508 28 Td (%s) Tj ET Q" % esc("Page %d of %d" % (pn, len(pages))))
        left = (PAGE_W - (COLS * CARD_W + (COLS - 1) * GAP_X)) / 2
        lay.append("page %d" % pn)
        for i, c in enumerate(group):
            w, h, idat = png(os.path.join(folder, c["file"]))
            ch = CARD_W * h / w
            x = left + (i % COLS) * (CARD_W + GAP_X)
            top = GRID_TOP - (i // COLS) * (ch + GAP_Y)
            name = "Im%d" % (i + 1)
            xobjs[name] = add(b"<< /Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace "
                              b"/DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /DecodeParms << "
                              b"/Predictor 15 /Colors 3 /BitsPerComponent 8 /Columns %d >> /Length %d >>"
                              b"\nstream\n" % (w, h, w, len(idat)) + idat + b"\nendstream")
            ops.append("q %.3f 0 0 %.3f %.3f %.3f cm /%s Do Q" % (CARD_W, ch, x, top - ch, name))
            lay.append("card %s %s %.5f %.5f %.5f %.5f" % (
                c["ref"], c["payload"], x / PAGE_W, (PAGE_H - top) / PAGE_H,
                (x + CARD_W) / PAGE_W, (PAGE_H - top + ch) / PAGE_H))
        data = zlib.compress("\n".join(ops).encode("latin-1"), 9)
        stream = add(b"<< /Length %d /Filter /FlateDecode >>\nstream\n" % len(data) + data + b"\nendstream")
        res = "<< /Font << /F1 %d 0 R /F2 %d 0 R >> /XObject << %s >> >>" % (
            f1, f2, " ".join("/%s %d 0 R" % kv for kv in xobjs.items()))
        kids.append(add("<< /Type /Page /Parent %d 0 R /MediaBox [0 0 %d %d] /Resources %s /Contents %d 0 R >>"
                        % (tree, PAGE_W, PAGE_H, res, stream)))
    objs[cat - 1] = "<< /Type /Catalog /Pages %d 0 R >>" % tree
    objs[tree - 1] = "<< /Type /Pages /Kids [%s] /Count %d >>" % (" ".join("%d 0 R" % k for k in kids), len(kids))
    created = datetime.datetime.now(datetime.timezone.utc).strftime("D:%Y%m%d%H%M%SZ")
    info = add("<< /Title (%s) /Producer (PET make_label_sheet.py) /CreationDate (%s) >>" % (esc(title), created))
    buf = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
    offsets = []
    for n, body in enumerate(objs, 1):
        offsets.append(len(buf))
        buf += b"%d 0 obj\n" % n + (body if isinstance(body, bytes) else body.encode("latin-1")) + b"\nendobj\n"
    xref = len(buf)
    buf += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1)
    for off in offsets:
        buf += b"%010d 00000 n \n" % off
    buf += b"trailer\n<< /Size %d /Root %d 0 R /Info %d 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (
        len(objs) + 1, cat, info, xref)
    with open(out, "wb") as f:
        f.write(buf)
    if layout:
        with open(layout, "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lay) + "\n")
    print("%s: %d cards on %d pages, %d bytes" % (out, len(cards), len(pages), len(buf)))


if __name__ == "__main__":
    if len(sys.argv) not in (4, 5):
        sys.exit(__doc__)
    main(*sys.argv[1:])
