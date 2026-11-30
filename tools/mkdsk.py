#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Daniel Spears - https://github.com/coco-workshop/memtest
"""Build a 35-track single-sided Disk Extended Color BASIC .DSK image.
usage: mkdsk.py out.dsk NAME.EXT:type:ascii:hostfile ..."""
import sys
TRK, SEC, SSZ = 35, 18, 256
img = bytearray([0xFF]) * (TRK * SEC * SSZ)
def off(t, s): return (t * SEC + s - 1) * SSZ
fat = bytearray([0xFF] * 68) + bytearray(SSZ - 68)
dirents = []
def gran_loc(g):
    t = g // 2
    if t >= 17: t += 1
    return t, (g % 2) * 9 + 1
next_g = 0
for spec in sys.argv[2:]:
    name, ftype, ascii_, path = spec.split(':')
    data = open(path, 'rb').read()
    base, ext = name.split('.')
    nsec = max(1, (len(data) + 255) // 256)
    grans = []
    remaining = nsec
    while remaining > 0:
        grans.append(next_g); next_g += 1; remaining -= 9
    for i, g in enumerate(grans):
        t, s = gran_loc(g)
        chunk = data[i * 9 * 256:(i + 1) * 9 * 256]
        img[off(t, s):off(t, s) + len(chunk)] = chunk
        fat[g] = grans[i + 1] if i + 1 < len(grans) else 0xC0 + (nsec - 9 * (len(grans) - 1))
    last = len(data) - (nsec - 1) * 256
    ent = (base.ljust(8)[:8] + ext.ljust(3)[:3]).encode() + bytes([
        int(ftype), 0xFF if ascii_ == '1' else 0, grans[0], last >> 8, last & 0xFF]) + bytes(16)
    dirents.append(ent)
img[off(17, 2):off(17, 2) + 256] = fat
d = b''.join(dirents)
img[off(17, 3):off(17, 3) + len(d)] = d
open(sys.argv[1], 'wb').write(img)
print('wrote', sys.argv[1], len(img), 'bytes, granules used', next_g)
