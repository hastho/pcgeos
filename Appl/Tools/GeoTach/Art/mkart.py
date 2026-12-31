#!/usr/bin/env python3
"""mkart.py - draw the GeoTach icons and write them as GOC monikers.

    python3 mkart.py [--preview DIR]

Writes, next to this script:
    gtIcon.goh  the application icon: large (64x40), standard (48x30) and
                tiny (32x20), and the one for the Express menu (15x15),
                each in colour (4 bit with mask) and mono
    gtArt.goh   the pictures of the start screen: one 40x40 picture for
                each application test and the gauge for the overall RPM
                (4 bit, no mask), in one data resource

The pictures are drawn here pixel by pixel in the 16 standard GEOS
colours, so the .goh files are the output of this script and are not
edited by hand.  --preview writes enlarged PNG files to look at.
"""
import math
import os
import sys

from PIL import Image, ImageDraw

# The 16 standard GEOS colours (C_BLACK .. C_WHITE)
PAL = [(0, 0, 0), (0, 0, 170), (0, 170, 0), (0, 170, 170), (170, 0, 0),
       (170, 0, 170), (170, 85, 0), (170, 170, 170), (85, 85, 85),
       (85, 85, 255), (85, 255, 85), (85, 255, 255), (255, 85, 85),
       (255, 85, 255), (255, 255, 85), (255, 255, 255)]
BLACK, BLUE, GREEN, CYAN, RED, VIOLET, BROWN, LGRAY, DGRAY, LBLUE, \
    LGREEN, LCYAN, LRED, LVIOLET, YELLOW, WHITE = range(16)
NONE = 16			# transparent


def canvas(w, h, bg=NONE):
    im = Image.new('P', (w, h), bg)
    im.putpalette(sum(PAL, ()) + (255, 0, 255) * 240)
    return im, ImageDraw.Draw(im)


# ---------------------------------------------------------------- gauge

def gauge(d, cx, cy, r, mono=False, needle=60):
    """A tachometer: dial, ticks over 270 degrees, red zone, needle."""
    ring = BLACK if mono else DGRAY
    face = WHITE if mono else BLACK
    tick = BLACK if mono else WHITE
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=ring)
    d.ellipse((cx - r + 2, cy - r + 2, cx + r - 2, cy + r - 2), fill=face)
    ticks = 9 if r >= 12 else 5
    for i in range(ticks):
        a = math.radians(225 - 270 * i / (ticks - 1))
        r1, r2 = r - 3, r - 3 - max(2, r // 5)
        col = tick
        if not mono and i >= ticks - 2:
            col = LRED
        d.line((round(cx + r1 * math.cos(a)), round(cy - r1 * math.sin(a)),
                round(cx + r2 * math.cos(a)), round(cy - r2 * math.sin(a))),
               fill=col)
    a = math.radians(needle)
    ln = r - 4
    d.line((cx, cy, round(cx + ln * math.cos(a)), round(cy - ln * math.sin(a))),
           fill=BLACK if mono else LRED, width=2 if r >= 12 else 1)
    hub = 2 if r >= 12 else 1
    d.ellipse((cx - hub, cy - hub, cx + hub, cy + hub),
              fill=BLACK if mono else YELLOW)


def speed_lines(d, x, y, n, length, col):
    for i in range(n):
        d.line((x - length + 2 * i, y + 3 * i, x, y + 3 * i), fill=col)


def app_icon(w, h, mono):
    im, d = canvas(w, h)
    r = h // 2 - 1
    cx = w // 2 + (h // 8)
    cy = h // 2
    col = BLACK if mono else LBLUE
    # three speed lines left of the dial
    for i, dy in enumerate((-r // 2, 0, r // 2)):
        x2 = cx - r - 2
        d.line((x2 - (w // 5) + abs(dy) // 2, cy + dy, x2, cy + dy), fill=col)
    gauge(d, cx, cy, r, mono)
    return im


def tool_icon(w, h, mono):
    """The dial alone, with a longer needle: there is no room for more."""
    im, d = canvas(w, h)
    c = w // 2
    d.ellipse((0, 0, w - 1, h - 1), fill=WHITE if mono else BLACK,
              outline=BLACK if mono else DGRAY)
    for x, y, col in ((3, 10, WHITE), (2, 6, WHITE), (4, 3, WHITE),
                      (7, 2, WHITE), (12, 7, LRED), (11, 10, LRED)):
        d.point((x, y), fill=BLACK if mono else col)
    d.line((c, c, c + 3, c - 4), fill=BLACK if mono else LRED)
    d.rectangle((c - 1, c, c, c + 1), fill=BLACK if mono else YELLOW)
    return im


# ------------------------------------------------------ start screen art

def button_bg():
    return canvas(40, 40, LGRAY)


def art_word():
    im, d = button_bg()
    d.rectangle((8, 3, 31, 36), fill=WHITE, outline=DGRAY)
    d.polygon(((25, 3), (31, 9), (25, 9)), fill=LGRAY, outline=DGRAY)
    d.line((11, 7, 21, 7), fill=BLUE)
    d.line((11, 8, 21, 8), fill=BLUE)
    for y, ln in ((12, 17), (15, 15), (18, 17), (21, 12),
                  (25, 17), (28, 16), (31, 9)):
        d.line((11, y, 11 + ln, y), fill=DGRAY)
    d.line((21, 31, 21, 34), fill=RED)		# text cursor
    return im


def art_cad():
    im, d = button_bg()
    d.rectangle((3, 3, 36, 36), fill=BLUE)
    for x in range(5, 36, 4):
        for y in range(5, 36, 4):
            d.point((x, y), fill=CYAN)
    d.rectangle((7, 8, 32, 30), outline=WHITE)	# floor plan
    d.line((19, 8, 19, 19), fill=WHITE)
    d.line((7, 19, 15, 19), fill=WHITE)
    d.ellipse((22, 20, 30, 28), outline=LCYAN)
    d.line((26, 24, 30, 24), fill=LCYAN)
    d.line((7, 33, 32, 33), fill=YELLOW)	# dimension line
    d.line((7, 32, 7, 34), fill=YELLOW)
    d.line((32, 32, 32, 34), fill=YELLOW)
    return im


def art_calc():
    im, d = button_bg()
    d.rectangle((3, 4, 36, 35), fill=WHITE, outline=DGRAY)
    d.rectangle((4, 5, 35, 8), fill=LGRAY)
    d.rectangle((4, 5, 8, 34), fill=LGRAY)
    for x in range(8, 36, 7):
        d.line((x, 5, x, 34), fill=DGRAY)
    for y in range(8, 35, 4):
        d.line((4, y, 35, y), fill=DGRAY)
    d.rectangle((15, 12, 22, 16), outline=BLACK)	# selected cell
    # bar chart in front
    d.rectangle((19, 21, 37, 37), fill=WHITE, outline=BLACK)
    for i, (hgt, col) in enumerate(((6, BLUE), (11, LRED), (8, GREEN), (13, BLUE))):
        x = 21 + 4 * i
        d.rectangle((x, 35 - hgt, x + 2, 35), fill=col)
    return im


def art_paint():
    im, d = button_bg()
    d.rectangle((3, 3, 36, 36), fill=WHITE, outline=DGRAY)
    d.arc((5, 8, 27, 30), 150, 360, fill=LRED, width=3)
    d.arc((9, 14, 33, 34), 190, 320, fill=BLUE, width=2)
    d.ellipse((6, 24, 13, 31), fill=YELLOW, outline=BROWN)
    d.ellipse((24, 6, 29, 11), fill=GREEN)
    # brush from the lower right
    d.line((36, 36, 26, 26), fill=BROWN, width=3)
    d.line((26, 26, 23, 23), fill=DGRAY, width=3)
    d.polygon(((23, 21), (20, 20), (21, 23)), fill=BLACK)
    d.line((22, 22, 19, 19), fill=BLACK, width=2)
    return im


def art_gauge():
    im, d = button_bg()
    gauge(d, 19, 20, 17)
    return im


# ------------------------------------------------------------- output

def rows_color(im, w, h, masked):
    out = []
    for y in range(h):
        px = [im.getpixel((x, y)) for x in range(w)]
        row = []
        if masked:
            for x0 in range(0, w, 8):
                b = 0
                for x in range(x0, x0 + 8):
                    b = (b << 1) | (1 if x < w and px[x] != NONE else 0)
                row.append(b)
        for x in range(0, w, 2):
            hi = px[x] if px[x] != NONE else 0
            lo = px[x + 1] if x + 1 < w and px[x + 1] != NONE else 0
            row.append((hi << 4) | lo)
        out.append(row)
    return out


def rows_mono(im, w, h):
    out = []
    for y in range(h):
        row = []
        for x0 in range(0, w, 8):
            b = 0
            for x in range(x0, x0 + 8):
                p = im.getpixel((x, y)) if x < w else NONE
                b = (b << 1) | (1 if p == BLACK else 0)
            row.append(b)
        out.append(row)
    return out


def hexrows(rows, indent='\t\t'):
    lines = []
    for row in rows:
        for i in range(0, len(row), 8):
            lines.append(indent + ', '.join('0x%02x' % b for b in row[i:i + 8]) + ',')
    return '\n'.join(lines)


HEAD = """/*
 * %s - generated by mkart.py from the drawing code in that script.
 * Do not edit: change mkart.py and run it again.
 */
"""

SIZES = (('L', 'large', 'icon', 64, 40, app_icon),
         ('S', 'standard', 'icon', 48, 30, app_icon),
         ('Y', 'tiny', 'icon', 32, 20, app_icon),
         ('T', 'tiny', 'tool', 15, 15, tool_icon))	# Express menu: up to 16 wide


def write_icons(path):
    parts = [HEAD % 'gtIcon.goh']
    for key, size, style, w, h, draw in SIZES:
        for mono in (False, True):
            im = draw(w, h, mono)
            name = 'GT%s%sMoniker' % (key, 'M' if mono else 'C')
            res = 'GT%s%sMonikerResource' % (key, 'M' if mono else 'C')
            if mono:
                rows = rows_mono(im, w, h)
                op = 'GSFillBitmapAtCP(%d)' % (6 + len(rows) * len(rows[0]))
                bm = 'Bitmap (%d, %d, 0, BMF_MONO)' % (w, h)
            else:
                rows = rows_color(im, w, h, True)
                op = 'GSDrawBitmapAtCP(%d)' % (6 + len(rows) * len(rows[0]))
                bm = 'Bitmap (%d, %d, 0, (BMF_4BIT | BMT_MASK))' % (w, h)
            parts.append("""@start %s, data;
@visMoniker %s = {
\tsize = %s;
\tstyle = %s;
\taspectRatio = normal;
\tcolor = %s;
\tcachedSize = %d, %d;
\tgstring {
\t\t%s,
\t\t%s,
%s
\t\tGSEndString()
\t}
}
@end %s;
""" % (res, name, size, style, 'gray1' if mono else 'color4', w, h, op, bm,
                hexrows(rows), res))
    write(path, '\n'.join(parts))


ART = (('gtArtWord', art_word), ('gtArtCad', art_cad), ('gtArtCalc', art_calc),
       ('gtArtPaint', art_paint), ('gtArtGauge', art_gauge))


def write_art(path):
    parts = [HEAD % 'gtArt.goh',
             '/* 40x40, 4 bits a pixel, no mask: a Bitmap header and the rows */',
             '@start GTArtResource, data;']
    for name, fn in ART:
        rows = rows_color(fn(), 40, 40, False)
        # Bitmap: B_width, B_height (words), B_compact, B_type (bytes)
        hdr = [40, 0, 40, 0, 0, 1]		# BMC_UNCOMPACTED, BMF_4BIT
        parts.append('@chunk byte %s[] = {\n%s\n%s\n};' % (
            name, '\t' + ', '.join('0x%02x' % b for b in hdr) + ',',
            hexrows(rows, '\t').rstrip(',')))
    parts.append('@end GTArtResource;\n')
    write(path, '\n'.join(parts))


def write(path, text):
    with open(path, 'wb') as f:
        f.write(text.replace('\n', '\r\n').encode('ascii'))


def preview(outdir):
    os.makedirs(outdir, exist_ok=True)
    for key, size, style, w, h, draw in SIZES:
        for mono in (False, True):
            im = draw(w, h, mono).convert('RGBA')
            px = im.load()
            for y in range(h):
                for x in range(w):
                    if px[x, y][:3] == (255, 0, 255):
                        px[x, y] = (255, 255, 255, 255) if mono else (0, 128, 128, 255)
            im.resize((w * 6, h * 6), Image.NEAREST).save(
                os.path.join(outdir, 'icon-%s%s.png' % (key, 'M' if mono else 'C')))
    strip = Image.new('RGB', (5 * 44, 40), (0, 0, 128))
    for i, (name, fn) in enumerate(ART):
        strip.paste(fn().convert('RGB'), (i * 44, 0))
    strip.resize((strip.width * 5, 200), Image.NEAREST).save(
        os.path.join(outdir, 'art.png'))


if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__))
    write_icons(os.path.join(here, 'gtIcon.goh'))
    write_art(os.path.join(here, 'gtArt.goh'))
    if len(sys.argv) > 2 and sys.argv[1] == '--preview':
        preview(sys.argv[2])
