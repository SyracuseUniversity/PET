"""PET (D102, 4; D70: the build script committed): a PET guide (PET-Guide.md)
as a PDF, from its Markdown, the same text.

Standard library only, so nothing is downloaded or installed: the PDF uses
the base-14 fonts every PDF viewer has (Helvetica, its bold and oblique,
and Courier), none embedded, with Helvetica's widths for line breaking
(the table below: Arial's advance widths, which are Helvetica's). The
Markdown it reads is a small subset: # ## ### headings, paragraphs,
"> " boxes (paragraphs and bullets in a tinted box), a line holding only
a form feed for a new page (D113),
"- " bullets, "1. " numbered items, ``` code blocks, and inline `code`,
**bold** and *italic*. ASCII only. The same input gives the same bytes.

  python -I deploy\\mackit\\guide\\build_guide_pdf.py <guide.md> <out.pdf>

It then checks what it wrote: every object where the cross-reference
table says, and every word of the Markdown in the PDF's text, in order.
"""
import re
import sys
import zlib

PAGE_W, PAGE_H = 612, 792            # US Letter, in points
LEFT, RIGHT, TOP, BOTTOM = 66, 66, 62, 62
TEXT_W = PAGE_W - LEFT - RIGHT
TITLE = "PET: Guide for Dominick"
FOOTER = "PET: Guide for Dominick, version 2, 8 November 2026"
CREATED = "D:20261108000000Z"
AUTHOR = "Darrel Ramasray, PET"

# Helvetica and Helvetica-Bold widths for ASCII 32..126, in 1/1000 em.
HELV = [278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556, 556,
        556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556, 1015, 667, 667, 722, 722, 667,
        611, 778, 722, 278, 500, 667, 556, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667,
        667, 611, 278, 278, 278, 469, 556, 333, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500,
        222, 833, 556, 556, 556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500, 334, 260, 334, 584]
HELV_B = [278, 333, 474, 556, 556, 889, 722, 238, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556, 556,
          556, 556, 556, 556, 556, 556, 556, 333, 333, 584, 584, 584, 611, 975, 722, 722, 722, 722, 667,
          611, 778, 722, 278, 556, 722, 611, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667,
          667, 611, 333, 278, 333, 584, 556, 333, 556, 611, 556, 611, 556, 333, 611, 611, 278, 278, 556,
          278, 889, 611, 611, 611, 611, 389, 556, 333, 611, 556, 778, 556, 556, 500, 389, 280, 389, 584]
BULLET = "\x95"                       # WinAnsiEncoding's bullet
FONTS = {"R": ("F1", "Helvetica"), "B": ("F2", "Helvetica-Bold"),
         "I": ("F3", "Helvetica-Oblique"), "C": ("F4", "Courier")}
BODY, BODY_LEAD = 10.5, 14.2
CODE, CODE_LEAD = 8.6, 11.0
HEAD = {1: (19, 26), 2: (14.5, 21), 3: (12, 17)}


def width(text, font, size):
    if font == "C":
        return 600 * len(text) * size / 1000
    table = HELV_B if font == "B" else HELV
    total = 0
    for ch in text:
        total += 350 if ch == BULLET else table[ord(ch) - 32]
    return total * size / 1000


def esc(text):
    out = []
    for ch in text:
        if ch in "\\()":
            out.append("\\" + ch)
        elif ch == BULLET:
            out.append("\\225")
        else:
            out.append(ch)
    return "".join(out)


INLINE = re.compile(r"(`[^`]+`|\*\*[^*]+\*\*|\*[^*]+\*)")


def runs(text, base="R"):
    """Inline markup to (text, font) runs."""
    out = []
    for part in INLINE.split(text):
        if not part:
            continue
        if part.startswith("`"):
            out.append((part[1:-1], "C"))
        elif part.startswith("**"):
            out.append((part[2:-2], "B"))
        elif part.startswith("*"):
            out.append((part[1:-1], "I"))
        else:
            out.append((part, base))
    return out


def words(rs):
    """Runs to words: each a list of (text, font) pieces, split at spaces."""
    ws, cur = [], []
    for text, font in rs:
        for i, piece in enumerate(text.split(" ")):
            if i > 0:
                if cur:
                    ws.append(cur)
                cur = []
            if piece:
                cur.append((piece, font))
    if cur:
        ws.append(cur)
    return ws


def wrap(rs, size, avail):
    """Greedy line breaking: a list of lines, each a list of (text, font)."""
    lines, line, used = [], [], 0.0
    space = width(" ", "R", size)
    for w in words(rs):
        ww = sum(width(t, f, size) for t, f in w)
        if line and used + space + ww > avail:
            lines.append(line)
            line, used = [], 0.0
        if ww > avail:  # one word wider than the line: split it
            for t, f in w:
                while t:
                    n = len(t)
                    while n > 1 and used + width(t[:n], f, size) > avail:
                        n -= 1
                    line.append((t[:n], f))
                    used += width(t[:n], f, size)
                    t = t[n:]
                    if t:
                        lines.append(line)
                        line, used = [], 0.0
            continue
        if line:
            line.append((" ", "R"))  # drawn as measured: Helvetica's space
            used += space
        line.extend(w)
        used += ww
    if line:
        lines.append(line)
    return lines


def blocks(md):
    """The Markdown as blocks: (kind, level or label, text or lines)."""
    out, para, i = [], [], 0
    lines = md.split("\n")

    def flush():
        if para:
            out.append(("p", 0, " ".join(para)))
            para.clear()
    while i < len(lines):
        ln = lines[i]
        if ln.startswith("```"):
            flush()
            j = i + 1
            code = []
            while not lines[j].startswith("```"):
                code.append(lines[j])
                j += 1
            out.append(("code", 0, code))
            i = j + 1
            continue
        if ln.startswith(">"):
            # A box ("> " lines): its paragraphs and bullets, inside a
            # tinted box with a bar down its left side.
            flush()
            inner = []
            while i < len(lines) and lines[i].startswith(">"):
                inner.append(lines[i][2:] if lines[i].startswith("> ") else "")
                i += 1
            out.append(("box", 0, blocks("\n".join(inner))))
            continue
        if ln == "":
            # D113: a line holding only a form feed starts a new page.
            flush()
            out.append(("break", 0, ""))
            i += 1
            continue
        m = re.match(r"(#{1,3}) (.*)", ln)
        if m:
            flush()
            out.append(("h", len(m.group(1)), m.group(2)))
        elif re.match(r"- ", ln) or re.match(r"\d+\. ", ln):
            flush()
            label, text = (BULLET, ln[2:]) if ln.startswith("- ") else ln.split(" ", 1)
            ind = 2 if ln.startswith("- ") else len(label) + 1
            while i + 1 < len(lines) and lines[i + 1].startswith(" " * ind) and lines[i + 1].strip():
                i += 1
                text += " " + lines[i].strip()
            out.append(("li", label, text))
        elif not ln.strip():
            flush()
        else:
            para.append(ln.strip())
        i += 1
    flush()
    return out


class Pages:
    def __init__(self):
        self.pages, self.ops, self.y = [], [], 0
        self.new()

    def new(self):
        if self.ops:
            self.pages.append(self.ops)
        self.ops, self.y = [], PAGE_H - TOP

    def need(self, h):
        if self.y - h < BOTTOM:
            self.new()

    def text(self, x, line, size):
        if x + sum(width(t, f, size) for t, f in line) > PAGE_W - RIGHT + 0.5:
            raise SystemExit(f"PET: a line runs past the right margin: {''.join(t for t, _ in line)[:60]}")
        for t, f in line:
            if t.strip() or t == " ":
                self.ops.append("BT /%s %.2f Tf %.2f %.2f Td (%s) Tj ET" % (FONTS[f][0], size, x, self.y, esc(t)))
            x += width(t, f, size)

    def rect(self, x, y, w, h, gray):
        self.ops.append("q %.3f g %.2f %.2f %.2f %.2f re f Q" % (gray, x, y, w, h))

    def rule(self, y):
        self.ops.append("q 0.6 G 0.6 w %.2f %.2f m %.2f %.2f l S Q" % (LEFT, y, PAGE_W - RIGHT, y))

    def finish(self):
        self.pages.append(self.ops)
        return self.pages


def layout(md):
    p = Pages()
    bl = blocks(md)
    for k, (kind, a, b) in enumerate(bl):
        if kind == "break":
            if p.y < PAGE_H - TOP:
                p.new()
            continue
        if kind == "h":
            size, lead = HEAD[a]
            lines = wrap(runs(b, "B"), size, TEXT_W)
            # A heading keeps at least three lines of what follows with it.
            p.need(lead * len(lines) + (8 if a < 3 else 4) + 3 * BODY_LEAD)
            if p.y < PAGE_H - TOP:
                p.y -= 10 if a == 1 else (9 if a == 2 else 5)
            for ln in lines:
                p.y -= size
                p.text(LEFT, ln, size)
                p.y -= lead - size
            if a <= 2:
                p.rule(p.y + 2)
                p.y -= 6
            else:
                p.y -= 2
        elif kind == "p":
            lines = wrap(runs(b), BODY, TEXT_W)
            for ln in lines:
                p.need(BODY_LEAD)
                p.y -= BODY
                p.text(LEFT, ln, BODY)
                p.y -= BODY_LEAD - BODY
            p.y -= 5
        elif kind == "li":
            ind = 16 if a == BULLET else 20
            lines = wrap(runs(b), BODY, TEXT_W - ind)
            for n, ln in enumerate(lines):
                p.need(BODY_LEAD)
                p.y -= BODY
                if n == 0:
                    p.text(LEFT + 4, [(a, "R")], BODY)
                p.text(LEFT + ind, ln, BODY)
                p.y -= BODY_LEAD - BODY
            p.y -= 3
            if k + 1 < len(bl) and bl[k + 1][0] != "li":
                p.y -= 3
        elif kind == "box":
            # Laid out first, so its height is known before the tint is
            # drawn beneath it; kept on one page.
            pad, bar = 10, 4
            inner_w = TEXT_W - 2 * pad - bar
            rows = []  # (x offset, line, gap after)
            for kk, (ik, ia, ib) in enumerate(b):
                if ik == "li":
                    ind = 16 if ia == BULLET else 20
                    for n, ln in enumerate(wrap(runs(ib), BODY, inner_w - ind)):
                        rows.append((ind, ([(ia, "R")] if n == 0 else []), ln, 0))
                    rows[-1] = rows[-1][:3] + (3,)
                else:
                    for ln in wrap(runs(ib), BODY, inner_w):
                        rows.append((0, [], ln, 0))
                    rows[-1] = rows[-1][:3] + (5,)
            h = sum(BODY_LEAD + g for *_, g in rows) + 2 * pad - rows[-1][3]
            p.need(h + 6)
            top = p.y
            p.rect(LEFT, top - h, TEXT_W, h, 0.92)
            p.rect(LEFT, top - h, bar, h, 0.45)
            p.y -= pad
            x0 = LEFT + bar + pad
            for ind, label, ln, gap in rows:
                p.y -= BODY
                if label:
                    p.text(x0 + 4, label, BODY)
                p.text(x0 + ind, ln, BODY)
                p.y -= BODY_LEAD - BODY + gap
            p.y = top - h - 8
        elif kind == "code":
            cols = int((TEXT_W - 16) / (0.6 * CODE))
            out, src = [], []
            for n, ln in enumerate(b):
                first = True
                while first or ln:
                    out.append(ln[:cols] if first else "    " + ln[:cols - 4])
                    src.append(n)
                    ln = ln[cols:] if first else ln[cols - 4:]
                    first = False
            i = 0
            while i < len(out):
                p.need(CODE_LEAD + 10)
                room = int((p.y - BOTTOM - 10) / CODE_LEAD)
                # D119: a page ends between two lines of the block, never
                # inside one line wrapped onto the next (it can break a word,
                # and the page's footer would come between its two halves),
                # unless that one line is longer than the whole page.
                end = i + room
                if end < len(out) and src[end] == src[end - 1]:
                    back = end
                    while back > i and src[back - 1] == src[end]:
                        back -= 1
                    if back > i:
                        end = back
                seg = out[i:end]
                h = len(seg) * CODE_LEAD + 8
                p.rect(LEFT, p.y - h, TEXT_W, h, 0.93)
                p.y -= 4
                for ln in seg:
                    p.y -= CODE
                    p.text(LEFT + 8, [(ln, "C")], CODE)
                    p.y -= CODE_LEAD - CODE
                p.y -= 4
                i += len(seg)
                if i < len(out):
                    p.new()
            p.y -= 8
    return p.finish()


def pdf(pages):
    objs = []

    def add(body):
        objs.append(body)
        return len(objs)
    cat = add(None)
    tree = add(None)
    fonts = {}
    for key, (name, base) in FONTS.items():
        fonts[name] = add(f"<< /Type /Font /Subtype /Type1 /BaseFont /{base} /Encoding /WinAnsiEncoding >>")
    res = "<< /Font << " + " ".join(f"/{n} {o} 0 R" for n, o in fonts.items()) + " >> >>"
    kids = []
    for n, ops in enumerate(pages, 1):
        foot = "Page %d of %d" % (n, len(pages))
        ops = ops + ["q 0.4 g BT /F1 8 Tf %.2f %.2f Td (%s) Tj ET Q" % (LEFT, BOTTOM - 28, esc(FOOTER)),
                     "q 0.4 g BT /F1 8 Tf %.2f %.2f Td (%s) Tj ET Q"
                     % (PAGE_W - RIGHT - width(foot, "R", 8), BOTTOM - 28, foot)]
        data = zlib.compress("\n".join(ops).encode("latin-1"), 9)
        stream = add(b"<< /Length %d /Filter /FlateDecode >>\nstream\n" % len(data) + data + b"\nendstream")
        kids.append(add(f"<< /Type /Page /Parent {tree} 0 R /MediaBox [0 0 {PAGE_W} {PAGE_H}] "
                        f"/Resources {res} /Contents {stream} 0 R >>"))
    objs[cat - 1] = f"<< /Type /Catalog /Pages {tree} 0 R >>"
    objs[tree - 1] = f"<< /Type /Pages /Kids [{' '.join(f'{k} 0 R' for k in kids)}] /Count {len(kids)} >>"
    info = add(f"<< /Title ({esc(TITLE)}) /Author ({esc(AUTHOR)}) /Producer (PET build_guide_pdf.py) "
               f"/CreationDate ({CREATED}) >>")
    out = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
    offsets = []
    for n, body in enumerate(objs, 1):
        offsets.append(len(out))
        out += b"%d 0 obj\n" % n
        out += body if isinstance(body, bytes) else body.encode("latin-1")
        out += b"\nendobj\n"
    xref = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1)
    for off in offsets:
        out += b"%010d 00000 n \n" % off
    out += b"trailer\n<< /Size %d /Root %d 0 R /Info %d 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (
        len(objs) + 1, cat, info, xref)
    return bytes(out)


def plain_words(md):
    """The Markdown's words without its markup, as the PDF's text holds them."""
    out, code = [], False
    for ln in md.split("\n"):
        if ln.startswith("```"):
            code = not code
            continue
        if code:
            out += ln.split()
            continue
        ln = re.sub(r"^#{1,3} |^- ", "", re.sub(r"^> ?", "", ln))
        out += " ".join(t for t, _ in runs(ln)).split()
    return out


def check(data, md):
    """Every object where the xref says; every word of the guide, in order."""
    start = int(data[data.rindex(b"startxref") + 10:].split()[0])
    head = data[start:].split(b"\n")
    count = int(head[1].split()[1])
    for n in range(1, count):
        off = int(head[2 + n][:10])
        if not data[off:].startswith(b"%d 0 obj" % n):
            raise SystemExit(f"PET: object {n} is not at its xref offset {off}")
    text = []
    for m in re.finditer(rb"stream\n(.*?)\nendstream", data, re.S):
        ops = zlib.decompress(m.group(1)).decode("latin-1")
        for s in re.findall(r"\(((?:\\.|[^\\)])*)\) Tj", ops):
            text.append(re.sub(r"\\(.)", r"\1", s.replace("\\225", BULLET)))
    pdf_words = "".join(text).replace(BULLET, " ").split()
    want = [w for w in plain_words(md)]
    flat = "".join(pdf_words)
    pos = 0
    for w in want:
        i = flat.find(w, pos)
        if i < 0:
            raise SystemExit(f"PET: the word {w!r} is missing from the PDF's text, or out of order")
        pos = i + len(w)
    return count - 1, len(want)


def main(src, dst):
    md = open(src, "rb").read().decode("ascii")
    if "\r" in md:
        raise SystemExit("PET: the guide has Windows line ends")
    pages = layout(md)
    data = pdf(pages)
    objs, nw = check(data, md)
    with open(dst, "wb") as f:
        f.write(data)
    print(f"ok   {dst}: {len(pages)} pages, {len(data)} bytes, {objs} objects where the xref says, "
          f"all {nw} words of the guide in its text, in order")


if __name__ == "__main__":
    # D111: build_guide_pdf.py <guide.md> <out.pdf> <title> <footer> <YYYYMMDD>
    # for the teammates' guide, whose PDF names no person (its author: the
    # PET project); with two arguments, the version-2 guide's values.
    if len(sys.argv) == 6:
        TITLE, FOOTER, CREATED, AUTHOR = sys.argv[3], sys.argv[4], "D:%s000000Z" % sys.argv[5], "PET project"
    elif len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(sys.argv[1], sys.argv[2])
