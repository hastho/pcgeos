#!/usr/bin/env python3
"""mklogo.py - the logo of the GeoAccelerator screen saver as picture files.

    python3 mklogo.py OUTDIR

Uses the same measures as DrawLogo() in geoaccel.goc.  The saver draws on
black; "white" has other colors for the streaks, the text and the bar, so
that the logo is good to see on a white page.  Writes for both versions
    gaccel-white.svg   any size, the text as outlines
    gaccel-white.png   1600 pixels wide, on white (or black)
    gaccel-white-t.png the same with a transparent background
    gaccel-white.gif   400 pixels wide, for GEOS and old browsers
Needs Pillow, fontTools and the font Nimbus Roman (URW), which has the shapes
of the font that GEOS uses.
"""
import os
import sys

from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.ttLib import TTFont
from PIL import Image, ImageChops, ImageDraw

FONT = '/usr/share/fonts/opentype/urw-base35/NimbusRoman-BoldItalic.otf'

# measures of geoaccel.goc
GX, GY, GR = 96, 40, 32
TEXT_X, BASELINE, TEXT_SIZE = 138, 50, 38
BAR_Y, BAR_H = 60, 6
STREAKS = [(34, 14, 4), (14, 26, 5), (0, 38, 6), (18, 51, 5), (40, 63, 4)]
TEXT = 'GeoAccelerator'
MARGIN = 6
PARTS = 48			# strips of a bar in the SVG file

COLORS = {
    'black': dict(back=(0, 0, 0), streak=((0, 0, 90), (110, 230, 255)),
                  text=(255, 255, 255), bar=((200, 0, 0), (255, 230, 60)),
                  rim=(170, 230, 255)),
    'white': dict(back=(255, 255, 255), streak=((222, 240, 255), (0, 110, 215)),
                  text=(0, 24, 96), bar=((200, 0, 0), (255, 176, 0)),
                  rim=(0, 50, 140)),
}
BALL = [((0, 60, 160), 0, 0, 32), ((0, 100, 210), 5, -5, 24),
        ((60, 160, 255), 9, -10, 13)]
GRID = (170, 230, 255)


def glyph_outlines():
    """list of contours; a contour is a list of ('M'|'L'|'C', points)"""
    font = TTFont(FONT)
    glyphs, cmap = font.getGlyphSet(), font.getBestCmap()
    k = TEXT_SIZE / font['head'].unitsPerEm
    x, out = TEXT_X, []
    for ch in TEXT:
        pen = DecomposingRecordingPen(glyphs)
        glyphs[cmap[ord(ch)]].draw(pen)
        for op, pts in pen.value:
            pts = [(x + p[0] * k, BASELINE - p[1] * k) for p in pts]
            if op == 'moveTo':
                out.append([('M', pts)])
            elif op in ('lineTo', 'curveTo'):
                out[-1].append(('L' if op == 'lineTo' else 'C', pts))
        x += glyphs[cmap[ord(ch)]].width * k
    return out, x


def bars(c, x_end):
    for x, y, h in STREAKS:
        yield x, GX, y, h, c['streak']
    yield TEXT_X, x_end, BAR_Y, BAR_H, c['bar']


def taper(x1, x2, y, h):
    return [(x1, y - .5), (x2, y - h / 2), (x2, y + h / 2 + 1), (x1, y + .5)]


def svg(c, contours, x_end, width, height):
    hexa = lambda rgb: '#%02x%02x%02x' % rgb
    o = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="%g %g %g %g">'
         % (-MARGIN, -MARGIN, width, height), '<title>GeoAccelerator</title>']
    # Strips of one color instead of gradients: every viewer can draw them.
    # They overlap a little, so that no gaps show.
    for x1, x2, y, h, (c1, c2) in bars(c, x_end):
        (_, ya), (_, yb), (_, yc), (_, yd) = taper(x1, x2, y, h)
        for i in range(PARTS):
            t, u = i / PARTS, min(1, (i + 1.3) / PARTS)
            o.append('<polygon fill="%s" points="%s"/>' % (
                hexa(tuple(round(p + (q - p) * (i + .5) / PARTS)
                           for p, q in zip(c1, c2))),
                ' '.join('%.2f,%.2f' % (x1 + (x2 - x1) * v, e + (f - e) * v)
                         for v, e, f in ((t, ya, yb), (u, ya, yb),
                                         (u, yd, yc), (t, yd, yc)))))
    for col, dx, dy, r in BALL:
        o.append('<circle cx="%d" cy="%d" r="%d" fill="%s"/>'
                 % (GX + dx, GY + dy, r, hexa(col)))
    o.append('<g fill="none" stroke="%s" stroke-width="1">' % hexa(GRID))
    for rx in (20, 7):
        o.append('<ellipse cx="%d" cy="%d" rx="%d" ry="%d"/>' % (GX, GY, rx, GR))
    for dy, w in ((0, 32), (-16, 28), (16, 28)):
        o.append('<path d="M%d %dH%d"/>' % (GX - w, GY + dy, GX + w))
    o.append('</g><circle cx="%d" cy="%d" r="%d" fill="none" stroke="%s" '
             'stroke-width="1"/>' % (GX, GY, GR, hexa(c['rim'])))
    d = ''.join(''.join(op + ' '.join('%.2f %.2f' % p for p in pts)
                        for op, pts in cont) + 'Z' for cont in contours)
    o.append('<path fill="%s" d="%s"/></svg>' % (hexa(c['text']), d))
    return '\n'.join(o) + '\n'


def flatten(cont):
    out = []
    for op, pts in cont:
        if op == 'C':
            p0, (p1, p2, p3) = out[-1], pts
            for i in range(1, 17):
                t = i / 16
                out.append(tuple((1-t)**3*a + 3*t*(1-t)**2*b + 3*t*t*(1-t)*c
                                 + t**3*d for a, b, c, d in zip(p0, p1, p2, p3)))
        else:
            out += pts
    return out


def picture(c, contours, x_end, width, height, pixels):
    """RGBA, drawn four times as large"""
    k = 4 * pixels / width
    size = (round(width * k), round(height * k))
    xy = lambda p: ((p[0] + MARGIN) * k, (p[1] + MARGIN) * k)
    im = Image.new('RGBA', size, c['back'] + (0,))

    def put(mask, paint):
        im.paste(paint, (0, 0), mask)

    def mask_of(draw_it):
        m = Image.new('L', size, 0)
        draw_it(ImageDraw.Draw(m))
        return m

    def ring(d, rx, ry, w=1):
        a, b = xy((GX - rx - w / 2, GY - ry - w / 2)), xy((GX + rx + w / 2, GY + ry + w / 2))
        d.ellipse(a + b, outline=255, width=round(w * k))

    for x1, x2, y, h, (c1, c2) in bars(c, x_end):
        line = Image.new('RGBA', (size[0], 1))
        for x in range(size[0]):
            t = min(1, max(0, (x / k - MARGIN - x1) / (x2 - x1)))
            line.putpixel((x, 0), tuple(round(a + (b - a) * t)
                                        for a, b in zip(c1, c2)) + (255,))
        put(mask_of(lambda d: d.polygon([xy(p) for p in taper(x1, x2, y, h)],
                                        fill=255)), line.resize(size))
    for col, dx, dy, r in BALL:
        put(mask_of(lambda d: d.ellipse(xy((GX + dx - r, GY + dy - r))
                    + xy((GX + dx + r, GY + dy + r)), fill=255)), col + (255,))

    def grid(d):
        for rx in (20, 7):
            ring(d, rx, GR)
        for dy, w in ((0, 32), (-16, 28), (16, 28)):
            d.rectangle(xy((GX - w, GY + dy - .5)) + xy((GX + w, GY + dy + .5)),
                        fill=255)
    put(mask_of(grid), GRID + (255,))
    put(mask_of(lambda d: ring(d, GR, GR)), c['rim'] + (255,))

    text = Image.new('1', size, 0)	# holes: the contours cancel out
    for cont in contours:
        m = Image.new('1', size, 0)
        ImageDraw.Draw(m).polygon([xy(p) for p in flatten(cont)], fill=1)
        text = ImageChops.logical_xor(text, m)
    put(text.convert('L'), c['text'] + (255,))
    # premultiplied, or the edges get the color of the background
    return im.convert('RGBa').resize((pixels, round(pixels * height / width)),
                                     Image.LANCZOS).convert('RGBA')


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    contours, x_end = glyph_outlines()
    width, height = x_end + 4 + 2 * MARGIN, 72 + 2 * MARGIN
    for name, c in COLORS.items():
        base = os.path.join(out, 'gaccel-' + name)
        with open(base + '.svg', 'w') as f:
            f.write(svg(c, contours, x_end, width, height))
        for pixels, kind in ((1600, 'png'), (400, 'gif')):
            im = picture(c, contours, x_end, width, height, pixels)
            full = Image.new('RGBA', im.size, c['back'] + (255,))
            full.alpha_composite(im)
            if kind == 'png':
                im.save(base + '-t.png', optimize=True)
                full.convert('RGB').save(base + '.png', optimize=True)
            else:
                full.convert('RGB').quantize(128).save(base + '.gif')


main()
