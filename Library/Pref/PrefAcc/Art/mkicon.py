#!/usr/bin/env python3
"""mkicon.py - draw the icon of the Preferences module Accelerator.

    python3 mkicon.py [--preview FILE.png]

Takes the icon of the Video module (frame and monitor) and puts the globe of
the pack in the place of its color bars.  Writes paIcon.goh with the versions
for 256 colors (own palette), 16 colors and mono.
This file is output: change this script and run it again.
"""
import math
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
VIDEO = os.path.join(HERE, '../../Prefvid/Art/mkrPrefVid.ui')
W, H = 64, 40

# The 16 standard GEOS colours (C_BLACK .. C_WHITE)
PAL = [(0, 0, 0), (0, 0, 170), (0, 170, 0), (0, 170, 170), (170, 0, 0),
       (170, 0, 170), (170, 85, 0), (170, 170, 170), (85, 85, 85),
       (85, 85, 255), (85, 255, 85), (85, 255, 255), (255, 85, 85),
       (255, 85, 255), (255, 255, 85), (255, 255, 255)]
BLACK, BLUE, LBLUE, LCYAN = 0, 1, 9, 11
BARS = {3, 5, 9, 10, 12, 14}		# colors of the bars, 16 colors
FIRST_HC = 7				# and the first one in 256 colors
NONE = None				# transparent

# globe, 256 colors: these replace the palette of the bars from FIRST_HC on
GLOBE = [(8, 10, 28), (14, 34, 92), (22, 60, 150), (34, 92, 204),
         (62, 132, 236), (110, 180, 250), (176, 222, 255), (24, 44, 120),
         (48, 84, 190)]


def read_moniker(name):
    """rows of color numbers (None = transparent), palette"""
    text = open(VIDEO, encoding='latin1').read()
    text = text[text.index('visMoniker %s =' % name):]
    text = text[text.index('Bitmap <'):text.index('GSEndString')]
    data = text[text.index('\n'):]
    pal = [tuple(int(v, 16) for v in m)
           for m in re.findall(r'RGBValue < *0x(\w+), 0x(\w+), 0x(\w+)', data)]
    if pal:
        data = data[data.rindex('RGBValue'):].split('>', 1)[1]
    data = [int(v, 16) for v in re.findall(r'0x(\w+)', data)]
    if 'PACKBITS' in text:
        src, data = data, []
        while src:
            n = src.pop(0)
            if n < 128:
                data += src[:n + 1]
                del src[:n + 1]
            elif n > 128:
                data += [src.pop(0)] * (257 - n)
    if 'BMF_MONO' in text:
        rows = [[data[y * 8 + x // 8] >> (7 - x % 8) & 1 for x in range(W)]
                for y in range(H)]
    else:
        rows = []
        for y in range(H):
            r = data[y * 40:y * 40 + 40]
            rows.append([(r[8 + x // 2] >> (0 if x & 1 else 4) & 15)
                         if r[x // 8] >> (7 - x % 8) & 1 else NONE
                         for x in range(W)])
    return rows, pal


def box(pixels):
    xs, ys = [x for x, y in pixels], [y for x, y in pixels]
    return min(xs), min(ys), max(xs), max(ys)


def draw_hc(rows, pal):
    """shaded, with soft edges: samples in each pixel, then nearest color"""
    pixels = [(x, y) for y in range(H) for x in range(W)
              if rows[y][x] is not NONE and rows[y][x] >= FIRST_HC]
    pal = pal[:FIRST_HC] + GLOBE
    x0, y0, x1, y1 = box(pixels)
    r = (y1 - y0 + 1) / 2 - 1.2
    cx, cy = x1 + 1 - r - 1.5, (y0 + y1 + 1) / 2

    def color(px, py):
        dx, dy = (px - cx) / r, (py - cy) / r
        d = math.hypot(dx, dy)
        if d > 1:
            # streaks behind the globe, brighter towards it
            for sy, left in ((-0.62, 4.5), (-0.2, 1), (0.22, 2.5), (0.64, 6)):
                if abs(dy - sy) < 0.5 / r and px < cx and px > x0 + left:
                    t = (px - x0 - left) / (cx - r * 0.8 - x0 - left)
                    return tuple(a + (b - a) * min(1, t) for a, b in
                                 zip(GLOBE[1], GLOBE[5]))
            return GLOBE[0]
        z = math.sqrt(1 - d * d)
        light = max(0, -0.45 * dx - 0.55 * dy + 0.7 * z)
        base = [a + (b - a) * light for a, b in zip((12, 30, 100),
                                                    (70, 145, 245))]
        # meridians and parallels, thin in the picture
        lon = abs(dx) / max(1e-6, math.sqrt(max(1e-6, 1 - dy * dy)))
        w = 0.42 / r
        line = (abs(dx) < w or abs(dy) < w or abs(abs(dy) - 0.52) < w
                or abs(lon - 0.55) * math.sqrt(1 - dy * dy) < w or d > 1 - w)
        if line:
            k = 0.35 + 0.45 * light
            base = [a + (b - a) * k for a, b in zip(base, (190, 230, 255))]
        return tuple(base)

    n = 6
    for x, y in pixels:
        c = [color(x + (i + .5) / n, y + (j + .5) / n)
             for i in range(n) for j in range(n)]
        c = [sum(v) / len(c) for v in zip(*c)]
        rows[y][x] = min(range(FIRST_HC, 16), key=lambda i: sum(
            (a - b) ** 2 for a, b in zip(pal[i], c)))
    return rows, pal


def draw_lines(pixels, mono):
    """the globe with full colors; returns {(x, y): color}"""
    x0, y0, x1, y1 = box(pixels)
    r = (y1 - y0) // 2 - 1
    cx, cy = x1 - r - 2, (y0 + y1) // 2
    line, fill = (1, 0) if mono else (LCYAN, BLUE)
    out = {p: 0 if mono else BLACK for p in pixels}

    def put(x, y, c):
        if (x, y) in out:
            out[x, y] = c
    for dy, cut in ((-(r // 2) - 1, 3), (0, 0), (r // 2 + 1, 3)):
        for x in range(x0 + 1 + cut, cx):
            put(x, cy + dy, line if mono else
                BLUE if x < x0 + cut + 4 else LBLUE)
    for y in range(-r, r + 1):
        half = round(math.sqrt((r + .4) ** 2 - y * y))
        for x in range(-half, half + 1):
            put(cx + x, cy + y, fill)
    for i in range(720):		# outline, one meridian on each side
        a = math.radians(i / 2)
        put(cx + round(r * math.cos(a)), cy + round(r * math.sin(a)), line)
        put(cx + round(r * .5 * math.cos(a)), cy + round(r * math.sin(a)),
            line)
    for y in (-(r // 2) - 1, 0, r // 2 + 1):
        half = round(math.sqrt(r * r - y * y))
        for x in range(-half, half + 1):
            put(cx + x, cy + y, line)
    return out


def icons():
    lc, _ = read_moniker('PrefVidLCMoniker')
    lm, _ = read_moniker('PrefVidLMMoniker')
    hc, pal = draw_hc(*read_moniker('PrefVidHCMoniker'))
    pixels = [(x, y) for y in range(H) for x in range(W) if lc[y][x] in BARS]
    for (x, y), c in draw_lines(pixels, False).items():
        lc[y][x] = c
    # the screen has the same place in the mono version
    for (x, y), c in draw_lines(pixels, True).items():
        lm[y][x] = c
    for y in range(11, 30):		# its dark corners
        for x in range(20, 47):
            if (x, y) not in pixels and lc[y][x] == 8:
                lm[y][x] = 1
    return ('HC', 'color8', hc, pal), ('LC', 'color4', lc, PAL), \
        ('LM', 'gray1', lm, None)


def moniker(key, color, rows, pal):
    data = []
    for row in rows:
        if pal is None:
            bits = row
        else:
            bits = [c is not NONE for c in row]
        line = [sum(bool(bits[x + i]) << (7 - i) for i in range(8))
                for x in range(0, W, 8)]
        if pal is not None:
            line += [(row[x] or 0) << 4 | (row[x + 1] or 0)
                     for x in range(0, W, 2)]
        data += [line[i:i + 8] for i in range(0, len(line), 8)]
    op, kind, size = 'GSDrawBitmapAtCP', '(BMF_4BIT | BMT_MASK)', 6
    head = []
    if pal is None:
        op, kind = 'GSFillBitmapAtCP', 'BMF_MONO'
    elif color == 'color8':
        # CBitmap: scan lines, offsets of data and palette, dpi; the palette
        kind = '(BMF_4BIT | BMT_MASK | BMT_PALETTE | BMT_COMPLEX)'
        head = ['0, 0, 40, 0, 0, 0, 70, 0, 20, 0, 72, 0, 72, 0,', '16, 0,']
        head += ['0x%02x, 0x%02x, 0x%02x,' % c for c in pal]
        size += 14 + 2 + 48
    size += sum(map(len, data))
    body = ['%s(%d),' % (op, size), 'Bitmap (%d, %d, 0, %s),' % (W, H, kind)]
    body += head + [', '.join('0x%02x' % b for b in r) + ',' for r in data]
    body += ['GSEndString()']
    name = 'PA%sMoniker' % key
    return '\n'.join(['@start %sResource, data;' % name,
                      '@visMoniker %s = {' % name, '\tsize = large;',
                      '\tstyle = icon;', '\taspectRatio = normal;',
                      '\tcolor = %s;' % color,
                      '\tcachedSize = %d, %d;' % (W, H), '\tgstring {'] +
                     ['\t\t' + b for b in body] +
                     ['\t}', '}', '@end %sResource;' % name, '', ''])


def main():
    all_icons = icons()
    text = '/*\n * paIcon.goh - generated by mkicon.py.\n' \
           ' * Do not edit: change the script and run it again.\n */\n\n'
    for icon in all_icons:
        text += moniker(*icon)
    with open(os.path.join(HERE, 'paIcon.goh'), 'wb') as f:
        f.write(text.replace('\n', '\r\n').encode('ascii'))
    if len(sys.argv) > 2 and sys.argv[1] == '--preview':
        from PIL import Image
        sheet = Image.new('RGB', (W * 3 + 8, H), (170, 170, 170))
        for i, (_, _, rows, pal) in enumerate(all_icons):
            pal = pal or [(255, 255, 255), (0, 0, 0)]
            for y in range(H):
                for x in range(W):
                    if rows[y][x] is not NONE:
                        sheet.putpixel((i * (W + 4) + x, y), pal[rows[y][x]])
        sheet.resize((sheet.width * 8, H * 8), 0).save(sys.argv[2])


if __name__ == '__main__':
    main()
