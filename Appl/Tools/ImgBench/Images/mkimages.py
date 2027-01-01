#!/usr/bin/env python3
"""Make the test pictures of Image Bench and print the checksums of the
decoded PNG and GIF pixels (the JPEG libraries round in their own way).

The pictures are computed, so they have no copyright and are the same
after each run with the same Pillow version."""
import os
import numpy as np
from PIL import Image, ImageDraw

W, H = 320, 240
OUT = os.path.dirname(os.path.abspath(__file__))


def noise(rng, cells):
    """Smooth noise: random values on a grid, enlarged to W x H."""
    a = (rng.random((cells * 3 // 4 + 1, cells + 1)) * 255).astype(np.uint8)
    return np.asarray(Image.fromarray(a).resize((W, H), Image.BICUBIC), float) / 255


def photo():
    """A landscape: sky with clouds, two ridges and a meadow."""
    rng = np.random.default_rng(1995)
    y, x = np.mgrid[0:H, 0:W].astype(float)
    cloud = sum(noise(rng, 4 << i) / (1 << i) for i in range(5)) / 2
    tex = sum(noise(rng, 20 << i) / (1 << i) for i in range(4)) / 2
    img = np.empty((H, W, 3))
    c = np.clip((cloud - 0.45) * 3, 0, 1)[..., None]
    sky = np.array([70, 120, 200]) + (y / H)[..., None] * np.array([110, 90, 40])
    img[:] = sky * (1 - c) + np.array([245, 245, 250]) * c
    far = 110 + 25 * np.sin(x / 37) + 9 * np.sin(x / 11)
    near = 150 + 20 * np.sin(x / 53 + 2) + 6 * np.sin(x / 7)
    for edge, col in ((far, (96, 104, 120)), (near, (60, 92, 48))):
        m = y > edge
        img[m] = (np.array(col) * (0.55 + 0.9 * tex[..., None]))[m]
    m = y > 195
    img[m] = (np.array([150, 130, 60]) * (0.5 + tex[..., None]))[m]
    img += rng.normal(0, 7, img.shape[:2])[..., None]          # grain of the film
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))


def screen():
    """A window with text, buttons and a chart in few colours."""
    im = Image.new('RGB', (W, H), (0, 128, 128))
    d = ImageDraw.Draw(im)
    d.rectangle((12, 10, 307, 229), fill=(192, 192, 192), outline=(0, 0, 0))
    d.rectangle((14, 12, 305, 26), fill=(0, 0, 128))
    d.text((20, 13), 'Image Bench - test picture', fill=(255, 255, 255))
    for i in range(12):
        d.text((22, 34 + i * 12), 'Line %02d: the quick brown fox' % (i + 1),
               fill=(0, 0, 0))
    cols = ((255, 0, 0), (0, 160, 0), (0, 0, 255), (255, 255, 0))
    for i in range(8):
        t = 170 - (i * 37) % 90
        d.rectangle((205 + i * 12, t, 214 + i * 12, 175), fill=cols[i % 4],
                    outline=(0, 0, 0))
    for i in range(4):
        d.rectangle((24 + i * 70, 196, 84 + i * 70, 216), fill=(224, 224, 224),
                    outline=(64, 64, 64))
        d.text((38 + i * 70, 200), 'Key %d' % i, fill=(0, 0, 0))
    return im.quantize(256, dither=Image.NONE)


def checksum(data):
    """Same as Checksum() in imgbench.goc."""
    a = np.cumsum(np.frombuffer(data, np.uint8).astype(np.uint64))
    return int(a.sum() & 0xffff) << 16 | int(a[-1] & 0xffff)


if __name__ == '__main__':
    p, s = photo(), screen()
    opt = dict(quality=75, optimize=False)
    f = lambda n: os.path.join(OUT, n)
    p.save(f('PHOTO420.JPG'), subsampling=2, **opt)
    p.save(f('PHOTO444.JPG'), subsampling=0, **opt)
    p.save(f('PHOTOPRG.JPG'), subsampling=2, progressive=True, **opt)
    p.save(f('PHOTO.PNG'), compress_level=9)
    s.save(f('SCREEN.PNG'), compress_level=9, bits=8)
    s.save(f('SCREEN.GIF'), optimize=False, interlace=0)
    for n in sorted(os.listdir(OUT)):
        if n.endswith(('PNG', 'GIF', 'JPG')):
            i = Image.open(f(n))
            print('%-13s %6d bytes  %-4s %08X' % (
                n, os.path.getsize(f(n)), i.mode, checksum(i.tobytes())))
