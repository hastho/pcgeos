#!/usr/bin/env python3
"""mkparts.py - draw the parts of the GeoSketch part libraries.

AUTHOR:  OpenCode/Thomas Hass
AI USE:  AI-generated (Claude), to be reviewed by the author

Writes one DXF file (R12) for each library, and a list with the name and the
window of each part. Import DXF reads the file, and the Scrapbook makes the
library from it, see README.md.

Usage: mkparts.py FOLDER

All parts are own drawings from common sizes. Sizes are in millimeters.
"""
import math
import os
import sys


class Part:
    def __init__(self, name):
        self.name = name
        self.items = []     # ('L', x1, y1, x2, y2) ('C', x, y, r)
                            # ('A', x, y, r, from, to) ('R', x1, y1, x2, y2)

    def line(self, *p):
        """Connected lines: x1, y1, x2, y2, ..."""
        for i in range(0, len(p) - 2, 2):
            self.items.append(('L',) + p[i:i + 4])
        return self

    def rect(self, x, y, w, h):
        self.items.append(('R', x, y, x + w, y + h))
        return self

    def circle(self, x, y, r):
        self.items.append(('C', x, y, r))
        return self

    def arc(self, x, y, r, a, b):
        self.items.append(('A', x, y, r, a, b))
        return self

    def round(self, x, y, w, h, r):
        """Rectangle with round corners"""
        self.line(x + r, y, x + w - r, y)
        self.line(x + w, y + r, x + w, y + h - r)
        self.line(x + w - r, y + h, x + r, y + h)
        self.line(x, y + h - r, x, y + r)
        self.arc(x + r, y + r, r, 180, 270)
        self.arc(x + w - r, y + r, r, 270, 360)
        self.arc(x + w - r, y + h - r, r, 0, 90)
        return self.arc(x + r, y + h - r, r, 90, 180)

    def bounds(self):
        xs, ys = [], []
        for t, *p in self.items:
            if t in 'LR':
                xs += p[0::2]
                ys += p[1::2]
                continue
            x, y, r = p[:3]
            a, b = p[3:] if t == 'A' else (0, 360)
            b += 360 * (b <= a)
            for w in [a, b] + [q for q in range(0, 721, 90) if a < q < b]:
                xs.append(x + r * math.cos(math.radians(w)))
                ys.append(y + r * math.sin(math.radians(w)))
        return min(xs), min(ys), max(xs), max(ys)


def door(name, w, left=True):
    """Leaf with its swing. The opening is at the lower side."""
    p = Part(name)
    if left:
        return p.rect(0, 0, 40, w).arc(0, 0, w, 0, 90)
    return p.rect(w - 40, 0, 40, w).arc(w, 0, w, 90, 180)


def window(name, w, wall=240):
    """Both sides of the wall, and the frame in the middle"""
    p = Part(name).rect(0, 0, w, wall)
    return p.rect(0, wall / 2 - 35, w, 70).line(0, wall / 2, w, wall / 2)


def stairs(name, w, steps, tread):
    p = Part(name).rect(0, 0, w, steps * tread)
    for i in range(1, steps):
        p.line(0, i * tread, w, i * tread)
    top = steps * tread - tread / 2
    p.circle(w / 2, tread / 2, 40)
    return p.line(w / 2, tread / 2 + 40, w / 2, top).line(
        w / 2 - 80, top - 160, w / 2, top, w / 2 + 80, top - 160)


def bed(name, w, pillows):
    p = Part(name).rect(0, 0, w, 2000).line(0, 1400, w, 1400)
    for i in range(pillows):
        c = w * (2 * i + 1) / (2 * pillows)
        p.round(c - 330, 1530, 660, 380, 80)
    return p


def sofa(name, w, seats):
    p = Part(name).rect(0, 0, w, 900)
    p.line(180, 0, 180, 680, w - 180, 680, w - 180, 0)
    for i in range(1, seats):
        x = 180 + (w - 360) * i / seats
        p.line(x, 0, x, 680)
    return p


def chair(p, x, y, side):
    """Chair of 450 x 450 around x, y. side: where its back is"""
    p.rect(x - 225, y - 225, 450, 450)
    o = 165
    if side in 'NS':
        o = o if side == 'N' else -o
        p.line(x - 225, y + o, x + 225, y + o)
    else:
        o = o if side == 'E' else -o
        p.line(x + o, y - 225, x + o, y + 225)


def table(name, w, d, across):
    p = Part(name).rect(0, 0, w, d)
    for i in range(across):
        x = w * (2 * i + 1) / (2 * across)
        chair(p, x, -255, 'S')
        chair(p, x, d + 255, 'N')
    return p


def round_table(name, r):
    p = Part(name).circle(0, 0, r)
    chair(p, 0, r + 255, 'N')
    chair(p, 0, -r - 255, 'S')
    chair(p, r + 255, 0, 'E')
    chair(p, -r - 255, 0, 'W')
    return p


def box(name, w, d, *lines):
    p = Part(name).rect(0, 0, w, d)
    for l in lines:
        p.line(*l)
    return p


def sink(name):
    p = Part(name).rect(0, 0, 1000, 600).round(60, 70, 420, 420, 60)
    p.circle(270, 280, 40)
    for i in range(6):
        p.line(560 + i * 70, 100, 560 + i * 70, 480)
    return p.circle(270, 540, 25)


def cooktop(name):
    p = Part(name).rect(0, 0, 600, 600)
    for x, y, r in ((165, 170, 90), (435, 170, 105), (165, 430, 105),
                    (435, 430, 90)):
        p.circle(x, y, r)
    return p


def toilet(name):
    p = Part(name).rect(0, 480, 380, 180)
    p.line(20, 480, 20, 170).line(360, 480, 360, 170)
    p.arc(190, 170, 170, 180, 360)
    p.line(70, 420, 70, 170).line(310, 420, 310, 170).line(70, 420, 310, 420)
    return p.arc(190, 170, 120, 180, 360)


def crown(name, size, bumps):
    """A tree from above: arcs around the crown, size x size with its arcs"""
    p = Part(name)
    step = 2 * math.pi / bumps
    # the ends of the arcs are on the circle r
    r = size / 2 / (math.cos(step / 2) + math.sin(step / 2))
    a = r * math.cos(step / 2)
    h = r * math.sin(step / 2)
    for i in range(bumps):
        m = i * step
        d = math.degrees(m)
        p.arc(a * math.cos(m), a * math.sin(m), h, (d - 90) % 360,
              (d + 90) % 360)
    p.circle(0, 0, r / 20)
    return p


def conifer(name, r, rays):
    p = Part(name)
    pts = []
    for i in range(2 * rays + 1):
        q = r if i % 2 == 0 else r * 0.6
        w = math.pi * i / rays
        pts += [q * math.cos(w), q * math.sin(w)]
    p.line(*pts)
    for i in range(rays):
        w = 2 * math.pi * i / rays
        p.line(0, 0, r * 0.75 * math.cos(w), r * 0.75 * math.sin(w))
    return p


def hedge(name, n):
    p = Part(name)
    for i in range(n):
        p.arc(250 * i + 125, 375, 125, 0, 180)
        p.arc(250 * i + 125, 125, 125, 180, 360)
    p.arc(0, 250, 125, 90, 270)
    return p.arc(250 * n, 250, 125, 270, 90)


def parasol(name, r):
    p = Part(name)
    pts = []
    for i in range(9):
        w = math.radians(45 * i + 22.5)
        pts += [r * math.cos(w), r * math.sin(w)]
        if i < 8:
            p.line(0, 0, pts[-2], pts[-1])
    p.line(*pts)
    return p.circle(0, 0, r / 2)


def car(name):
    p = Part(name).round(0, 0, 1800, 4500, 350)
    p.line(200, 2900, 1600, 2900, 1450, 2350, 350, 2350, 200, 2900)
    p.line(300, 700, 1500, 700, 1420, 1100, 380, 1100, 300, 700)
    p.line(200, 2900, 200, 3150).line(1600, 2900, 1600, 3150)
    return p.line(350, 1100, 350, 2350).line(1450, 1100, 1450, 2350)


def socket(name, lines):
    """Half circle on the wall, with its connection"""
    p = Part(name).arc(0, 0, 3, 0, 180).line(-3, 0, 3, 0)
    for l in lines:
        p.line(*l)
    return p


def switch(name, *angles):
    """Circle, and a handle with a hook for each angle"""
    p = Part(name).circle(0, 0, 1.25)
    for a in angles:
        w = math.radians(a)
        c, s = math.cos(w), math.sin(w)
        p.line(1.25 * c, 1.25 * s, 7 * c, 7 * s, 7 * c + 2 * s, 7 * s - 2 * c)
    return p


def lamp(name):
    q = 3 * math.sqrt(0.5)
    return Part(name).circle(0, 0, 3).line(-q, -q, q, q).line(-q, q, q, -q)


def north(name):
    p = Part(name).circle(0, 0, 10).line(0, -10, 0, 16)
    p.line(-4, 6, 0, 16, 4, 6, 0, 8, -4, 6)
    # the letter, above the arrow
    return p.line(-2, 18, -2, 23, 2, 18, 2, 23)


def scale_bar(name):
    p = Part(name)
    for i in range(5):
        p.rect(i * 10, 0, 10, 2)
        if i % 2:
            p.line(i * 10, 1, i * 10 + 10, 1)
    return p


# title, note of the file, unit of the layout in mm, width of a row, parts
def libraries():
    return [
        ('Doors and Windows', 'Doors and windows, 1:50', 50, [
            door('Door 76 cm, left', 760),
            door('Door 76 cm, right', 760, False),
            door('Door 88.5 cm, left', 885),
            door('Door 88.5 cm, right', 885, False),
            door('Door 101 cm, left', 1010),
            door('Door 101 cm, right', 1010, False),
            Part('Double door 176 cm').rect(0, 0, 40, 880)
            .rect(1720, 0, 40, 880).arc(0, 0, 880, 0, 90)
            .arc(1760, 0, 880, 90, 180),
            Part('Sliding door 200 cm').rect(0, 40, 1040, 40)
            .rect(960, 0, 1040, 40),
            window('Window 76 cm', 760),
            window('Window 101 cm', 1010),
            window('Window 126 cm', 1260),
            window('Window 176 cm', 1760),
            stairs('Stairs 100 cm, 15 steps', 1000, 15, 270),
        ]),
        ('Furniture', 'Furniture, 1:50', 50, [
            bed('Bed 90 x 200 cm', 900, 1),
            bed('Bed 140 x 200 cm', 1400, 2),
            bed('Bed 180 x 200 cm', 1800, 2),
            box('Night table 45 x 40 cm', 450, 400, (0, 50, 450, 50)),
            box('Wardrobe 100 x 60 cm', 1000, 600, (500, 0, 500, 600),
                (40, 300, 960, 300)),
            box('Wardrobe 200 x 60 cm', 2000, 600, (1000, 0, 1000, 600),
                (40, 300, 1960, 300)),
            sofa('Armchair 90 x 90 cm', 900, 1),
            sofa('Sofa 160 x 90 cm', 1600, 2),
            sofa('Sofa 210 x 90 cm', 2100, 3),
            Part('Coffee table 110 x 60 cm').round(0, 0, 1100, 600, 80),
            table('Table 160 x 90 cm, 6 chairs', 1600, 900, 3),
            round_table('Round table 110 cm, 4 chairs', 550),
            box('Desk 160 x 80 cm', 1600, 800, (1150, 0, 1150, 800)),
            Part('Office chair').circle(0, 0, 250).arc(0, 0, 310, 30, 150)
            .line(217, 125, 268.5, 155).line(-217, 125, -268.5, 155),
            box('Bookshelf 80 x 30 cm', 800, 300, (0, 0, 800, 300)),
        ]),
        ('Kitchen and Bath', 'Kitchen and bath, 1:25', 25, [
            box('Base cabinet 60 cm', 600, 600, (0, 40, 600, 40)),
            box('Wall cabinet 60 cm', 600, 350, (0, 30, 600, 30)),
            sink('Sink with drainer 100 cm'),
            cooktop('Cooktop 60 cm'),
            box('Refrigerator 60 cm', 600, 600, (0, 60, 600, 60),
                (300, 200, 300, 480), (179, 270, 421, 410),
                (179, 410, 421, 270)),
            box('Dishwasher 60 cm', 600, 600, (0, 40, 600, 40),
                (0, 40, 600, 600), (0, 600, 600, 40)),
            box('Washing machine 60 cm', 600, 600,
                (0, 60, 600, 60)).circle(300, 330, 200),
            Part('Bathtub 170 x 75 cm').rect(0, 0, 1700, 750)
            .round(70, 70, 1560, 610, 200).circle(300, 375, 30),
            box('Shower 90 x 90 cm', 900, 900, (0, 0, 410, 410),
                (490, 490, 900, 900), (0, 900, 410, 490),
                (490, 410, 900, 0)).circle(450, 450, 57),
            Part('Washbasin 60 x 48 cm').round(0, 0, 600, 480, 90)
            .round(70, 60, 460, 290, 110).circle(300, 205, 20)
            .circle(300, 415, 22),
            toilet('Toilet 38 x 66 cm'),
        ]),
        ('Garden', 'Garden, 1:100', 100, [
            crown('Tree 3 m', 3000, 12),
            crown('Tree 5 m', 5000, 16),
            crown('Shrub 1 m', 1000, 8),
            conifer('Conifer 2 m', 1000, 12),
            conifer('Conifer 4 m', 2000, 12),
            hedge('Hedge 2 m', 7),
            hedge('Hedge 4 m', 15),
            round_table('Garden table with 4 chairs', 500),
            parasol('Parasol 3 m', 1500 / math.cos(math.pi / 8)),
            box('Bench 150 cm', 1500, 500, (0, 130, 1500, 130),
                (0, 260, 1500, 260), (0, 420, 1500, 420)),
            car('Car 180 x 450 cm'),
        ]),
        ('Electrical Symbols', 'Electrical symbols, size on paper', 1, [
            socket('Socket', [(0, 3, 0, 6)]),
            socket('Socket with earth', [(0, 3, 0, 6), (-3, 3, 3, 3)]),
            socket('Double socket with earth',
                   [(0, 3, 0, 7), (-3, 3, 3, 3), (-2, 4, 2, 6)]),
            switch('Switch', 60),
            switch('Two-circuit switch', 60, 120),
            switch('Two-way switch', 60, 240),
            lamp('Ceiling light'),
            lamp('Wall light').line(-3, -4, 3, -4).line(0, -4, 0, -3),
            Part('Fluorescent light').line(-8, 0, 8, 0).line(-8, -2, -8, 2)
            .line(8, -2, 8, 2),
            Part('Push button').circle(0, 0, 2.5).circle(0, 0, 1),
            Part('Bell').arc(0, 0, 3, 0, 180).line(-3, 0, 3, 0)
            .line(-1, 0, -1, -3).line(1, 0, 1, -3),
            box('Distribution board', 12, 5, (0, 0, 12, 5)),
            Part('Antenna socket').line(0, 0, 0, 7).line(-3, 7, 0, 3.5, 3, 7),
            Part('Earth').line(0, 0, 0, 5).line(-3, 0, 3, 0)
            .line(-2, -1, 2, -1).line(-1, -2, 1, -2),
        ]),
        ('Drawing Symbols', 'Drawing symbols, size on paper', 1, [
            north('North arrow'),
            scale_bar('Scale bar 5 cm'),
            Part('First-angle projection').line(0, -5, 0, 5)
            .line(20, -2.5, 20, 2.5).line(0, 5, 20, 2.5)
            .line(0, -5, 20, -2.5).line(-3, 0, 23, 0)
            .circle(34, 0, 5).circle(34, 0, 2.5).line(26, 0, 42, 0)
            .line(34, -8, 34, 8),
            Part('Section arrow').line(0, 0, 0, 12).line(0, 9, 10, 9)
            .line(6, 7.5, 10, 9, 6, 10.5),
            Part('Level mark').line(-8, 0, 12, 0)
            .line(0, 0, -3, 5, 3, 5, 0, 0),
            Part('Grid axis circle').circle(0, 0, 4).line(0, -4, 0, -24),
            Part('Detail circle').circle(0, 0, 12).circle(20, 20, 5)
            .line(8.485, 8.485, 16.464, 16.464),
            Part('Revision triangle').line(-5, 0, 5, 0, 0, 8.66, -5, 0),
            Part('Break line').line(0, 0, 15, 0, 17, 5, 19, -5, 21, 0, 36, 0),
            Part('Surface finish').line(-3, 5, 0, 0, 6, 10),
        ]),
    ]


def dxf_item(out, item, dx, dy):
    def put(*pairs):
        for code, value in pairs:
            out.append(str(code))
            out.append('%.6f' % value if isinstance(value, float)
                       else str(value))
    t, *p = item
    if t == 'R':
        x1, y1, x2, y2 = p
        put((0, 'POLYLINE'), (8, 0), (66, 1), (70, 1))
        for x, y in ((x1, y1), (x2, y1), (x2, y2), (x1, y2)):
            put((0, 'VERTEX'), (8, 0), (10, float(x + dx)),
                (20, float(y + dy)))
        put((0, 'SEQEND'), (8, 0))
        return
    if t == 'L':
        put((0, 'LINE'), (8, 0), (10, float(p[0] + dx)),
            (20, float(p[1] + dy)), (11, float(p[2] + dx)),
            (21, float(p[3] + dy)))
        return
    put((0, 'CIRCLE' if t == 'C' else 'ARC'), (8, 0), (10, float(p[0] + dx)),
        (20, float(p[1] + dy)), (40, float(p[2])))
    if t == 'A':
        put((50, float(p[3])), (51, float(p[4])))


def main():
    folder = sys.argv[1]
    for number, (title, note, scale, parts) in enumerate(libraries(), 1):
        assert len(note) <= 49
        # rows on a page of 190 mm x 240 mm, 6 mm between the parts
        gap = 6 * scale
        width = 190 * scale
        # 10 mm from the zero point, thus the windows are on the page
        edge = 10 * scale
        x = y = high = right = 0
        out = ['0', 'SECTION', '2', 'HEADER', '9', '$INSUNITS', '70', '4',
               '0', 'ENDSEC', '0', 'SECTION', '2', 'ENTITIES']
        rows = []
        for p in parts:
            assert len(p.name) <= 31, p.name
            x1, y1, x2, y2 = p.bounds()
            if x and x + x2 - x1 > width:
                x = 0
                y += high + gap
                high = 0
            for item in p.items:
                dxf_item(out, item, edge + x - x1, edge + y - y1)
            rows.append('%s\t%.1f\t%.1f\t%.1f\t%.1f' % (
                p.name, edge + x, edge + y, edge + x + x2 - x1,
                edge + y + y2 - y1))
            x += x2 - x1 + gap
            right = max(right, x - gap)
            high = max(high, y2 - y1)
        out += ['0', 'ENDSEC', '0', 'EOF']
        print('%-20s 1:%-4d %2d parts, %4.0f x %3.0f mm on paper' % (
            title, scale, len(parts), right / scale, (y + high) / scale))
        name = os.path.join(folder, 'PARTS%d' % number)
        with open(name + '.DXF', 'w', newline='\r\n') as f:
            f.write('\n'.join(out) + '\n')
        with open(name + '.TXT', 'w') as f:
            f.write('\n'.join([title, note] + rows) + '\n')


if __name__ == '__main__':
    main()
