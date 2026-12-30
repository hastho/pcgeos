#!/usr/bin/env python3
"""mkicon.py - draw the icons of the GeoAccelerator Pack tools.

    python3 mkicon.py [--preview FILE.png]

Writes the monikers in four sizes (the smallest is for menus), each in colour (4 bit with mask) and
mono:
    asIcon.goh                      Accelerator Settings: the globe of the
                                    pack on a monitor
    ../../MonPower/Art/mpIcon.ui    Monitor Power: a monitor at night
These files are output: change this script and run it again.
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

SIZES = (('L', 'large', 64, 40), ('S', 'standard', 48, 30),
         ('Y', 'tiny', 32, 20), ('T', 'tiny', 15, 15))


def monitor(w, h, mono):
    """An empty monitor; returns the image, the pen and the screen's box."""
    im = Image.new('P', (w, h), NONE)
    im.putpalette(sum(PAL, ()) + (255, 0, 255) * 240)
    d = ImageDraw.Draw(im)
    foot = max(3, h // 8)
    bw = min(w, (h - foot) * 4 // 3 + 1)
    x0 = (w - bw) // 2
    x1, y1 = x0 + bw - 1, h - foot - 1
    edge = 3 if h >= 30 else 2 if h >= 20 else 1
    case = WHITE if mono else LGRAY
    cx = w // 2
    d.rectangle((cx - bw // 8, y1, cx + bw // 8, h - 2), fill=case,
                outline=BLACK)
    d.line((cx - bw // 4, h - 1, cx + bw // 4, h - 1), fill=BLACK)
    d.rectangle((x0, 0, x1, y1), fill=case, outline=BLACK)
    if not mono and edge > 1:
        d.line((x0 + 1, 1, x1 - 1, 1), fill=WHITE)
        d.line((x0 + 1, 1, x0 + 1, y1 - 1), fill=WHITE)
    box = (x0 + edge, edge, x1 - edge, y1 - edge - (1 if h >= 30 else 0))
    d.rectangle(box, fill=WHITE if mono else BLACK, outline=BLACK)
    return im, d, (box[0] + 1, box[1] + 1, box[2] - 1, box[3] - 1)


def settings_icon(w, h, mono):
    im, d, (x0, y0, x1, y1) = monitor(w, h, mono)
    r = (y1 - y0) // 2 - (1 if h >= 20 else 0)
    cx, cy = x1 - r - 1, (y0 + y1) // 2
    line = BLACK if mono else LCYAN
    # streaks behind the globe, the middle one longest
    step = max(2, r // 2)
    short = 3 if h >= 20 else 1
    for dy, cut in ((-step, short), (0, 0), (step, short)):
        left = x0 + 1 + cut
        d.line((left, cy + dy, cx, cy + dy), fill=BLACK if mono else LBLUE)
        if not mono:
            d.line((left, cy + dy, (left + cx - r) // 2, cy + dy), fill=BLUE)
    d.ellipse((cx - r, cy - r, cx + r, cy + r),
              fill=WHITE if mono else BLUE, outline=line)
    d.line((cx - r, cy, cx + r, cy), fill=line)
    if r >= 7:
        q = r // 2
        d.ellipse((cx - q, cy - r, cx + q, cy + r), outline=line)
        e = round(math.sqrt(r * r - q * q))
        d.line((cx - e, cy - q, cx + e, cy - q), fill=line)
        d.line((cx - e, cy + q, cx + e, cy + q), fill=line)
    else:
        d.line((cx, cy - r, cx, cy + r), fill=line)
    return im


def power_icon(w, h, mono):
    im, d, (x0, y0, x1, y1) = monitor(w, h, mono)
    if mono:
        d.rectangle((x0, y0, x1, y1), fill=BLACK)
    r = (y1 - y0) // 2 - (1 if h >= 20 else 0)
    cx, cy = (x0 + x1) // 2 - r // 3, (y0 + y1) // 2
    # the moon: a disk with a bite taken out of it
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=WHITE if mono else YELLOW)
    c = max(3, r * 2 // 3)
    d.ellipse((cx - r + c, cy - r - 1, cx + r + c, cy + r - 1), fill=BLACK)
    for dx, dy in ((r + 2, -r // 2), (r // 2 + 1, r // 4), (r + 4, r - 1)):
        if cx + dx <= x1:
            d.point((cx + dx, cy + dy), fill=WHITE)
    return im


def rows_color(im, w, h):
    out = []
    for y in range(h):
        px = [im.getpixel((x, y)) for x in range(w)]
        px += [NONE] * (-w % 8)
        row = [sum((px[x0 + i] != NONE) << (7 - i) for i in range(8))
               for x0 in range(0, w, 8)]
        px = [0 if p == NONE else p for p in px]
        row += [px[x] << 4 | px[x + 1] for x in range(0, (w + 1) // 2 * 2, 2)]
        out.append(row)
    return out


def rows_mono(im, w, h):
    return [[sum((x0 + i < w and im.getpixel((x0 + i, y)) == BLACK) << (7 - i)
                 for i in range(8)) for x0 in range(0, w, 8)]
            for y in range(h)]


def moniker(prefix, draw, key, size, w, h, mono, goc):
    im = draw(w, h, mono)
    rows = rows_mono(im, w, h) if mono else rows_color(im, w, h)
    name = '%s%s%sMoniker' % (prefix, key, 'M' if mono else 'C')
    n = 6 + len(rows) * len(rows[0])
    op = 'GSFillBitmapAtCP' if mono else 'GSDrawBitmapAtCP'
    data = [row[i:i + 8] for row in rows for i in range(0, len(row), 8)]
    data = [', '.join('0x%02x' % b for b in r) for r in data]
    if goc:
        kind = 'BMF_MONO' if mono else '(BMF_4BIT | BMT_MASK)'
        body = ['%s(%d),' % (op, n), 'Bitmap (%d, %d, 0, %s),' % (w, h, kind)]
        body += [r + ',' for r in data] + ['GSEndString()']
        start, vis, end = '@start %s, data;', '@visMoniker %s = {', '@end %s;'
    else:
        kind = 'BMF_MONO' if mono else 'BMF_4BIT or mask BMT_MASK'
        body = ['GSBeginString', '%s %d' % (op, n),
                'Bitmap <%d,%d,0,%s>' % (w, h, kind)]
        body += ['db\t' + r for r in data] + ['GSEndString']
        start, vis, end = 'start %s, data;', 'visMoniker %s = {', 'end %s;'
    res = name + 'Resource'
    return '\n'.join([start % res, vis % name, '\tsize = %s;' % size,
                      '\tstyle = %s;' % ('tool' if key == 'T' else 'icon'), '\taspectRatio = normal;',
                      '\tcolor = %s;' % ('gray1' if mono else 'color4'),
                      '\tcachedSize = %d, %d;' % (w, h), '\tgstring {'] +
                     ['\t\t' + b for b in body] +
                     ['\t}', '}', end % res, '', ''])


def write(path, prefix, draw, goc):
    text = '/*\n * %s - generated by AccelSet/Art/mkicon.py.\n' \
           ' * Do not edit: change the script and run it again.\n */\n\n' \
           % os.path.basename(path)
    for key, size, w, h in SIZES:
        for mono in (False, True):
            text += moniker(prefix, draw, key, size, w, h, mono, goc)
    with open(path, 'wb') as f:
        f.write(text.replace('\n', '\r\n').encode('ascii'))


def preview(path):
    sheet = Image.new('RGB', (170 * 5, 90 * 5), (170, 170, 170))
    for row, (draw, mono) in enumerate(((settings_icon, False),
                                        (power_icon, False))):
        x = 2
        for _, _, w, h in SIZES:
            for y, m in ((2 + row * 44, False),):
                im = draw(w, h, m).convert('RGB').resize((w * 5, h * 5),
                                                         Image.NEAREST)
                sheet.paste(im, (x * 5, y * 5))
            x += w + 2
    sheet.save(path)
    mono = Image.new('RGB', (170 * 5, 90 * 5), (255, 255, 255))
    for row, draw in enumerate((settings_icon, power_icon)):
        x = 2
        for _, _, w, h in SIZES:
            im = draw(w, h, True).convert('RGB').resize((w * 5, h * 5),
                                                        Image.NEAREST)
            mono.paste(im, (x * 5, (2 + row * 44) * 5))
            x += w + 2
    mono.save(path.replace('.png', '-mono.png'))


if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__))
    write(os.path.join(here, 'asIcon.goh'), 'AS', settings_icon, True)
    write(os.path.join(here, '../../MonPower/Art/mpIcon.ui'), 'MP',
          power_icon, False)
    if len(sys.argv) > 2 and sys.argv[1] == '--preview':
        preview(sys.argv[2])
