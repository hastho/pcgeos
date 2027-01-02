#!/usr/bin/env python3
"""chkparts.py - compare part libraries with the lists of mkparts.py.

AUTHOR:  OpenCode/Thomas Hass
AI USE:  AI-generated (Claude), to be reviewed by the author

Usage: chkparts.py FOLDER-WITH-LISTS LIBRARY...

Each name must be in the library one time, its picture must have the size of
the list, and the document notes must be correct. This finds a page with the
name of another part. The structures are in CInclude/Objects/clipbrd.goh.
"""
import glob
import os
import re
import struct
import sys

NAME_SIZE = 33          # ClipboardItemNameBuffer
FORMAT_SIZE = 18        # ClipboardItemFormatInfo
CIF_GRAPHICS_STRING = 1


def picture_size(data, start):
    """Size in points from the ClipboardItemHeader with its name at start"""
    count, = struct.unpack_from('<H', data, start + NAME_SIZE)
    if not 1 <= count <= 10:
        return None
    for i in range(count):
        maker, kind, width, height = struct.unpack_from(
            '<4H', data, start + NAME_SIZE + 6 + i * FORMAT_SIZE)
        if (maker, kind) == (0, CIF_GRAPHICS_STRING):
            return width, height
    return None


def main():
    libraries = {}
    for name in sys.argv[2:]:
        with open(name, 'rb') as f:
            data = f.read()
        libraries[data[4:40].split(b'\0')[0].decode('latin1')] = data

    errors = parts = 0
    for name in sorted(glob.glob(os.path.join(sys.argv[1], 'PARTS*.TXT'))):
        with open(name) as f:
            title, note, *rows = f.read().splitlines()
        data = libraries.get(title, b'')
        scale = re.search(r'1:(\d+)', note)
        factor = 72 / 25.4 / (int(scale.group(1)) if scale else 1)
        if note.encode() not in data[:256]:
            print('%s: wrong document notes' % title)
            errors += 1
        for row in rows:
            part, *box = row.split('\t')
            x1, y1, x2, y2 = map(float, box)
            want = (x2 - x1) * factor, (y2 - y1) * factor
            # A picture is up to 4 points larger, with the width of the line.
            # The bytes after the zero are not always zero. A name that ends
            # like this one has no zero before it.
            key = b'\0' + part.encode() + b'\0'
            sizes = [s for s in (picture_size(data, m.start() + 1) for m in
                     re.finditer(re.escape(key), data)) if s]
            parts += 1
            if len(sizes) != 1 or any(
                    not -1 < a - b < 4 for a, b in zip(sizes[0], want)):
                print('%s, %s: %s, not %.0f x %.0f' % (
                    (title, part, sizes) + want))
                errors += 1
    print('%d parts, %d errors' % (parts, errors))
    return errors != 0


if __name__ == '__main__':
    sys.exit(main())
