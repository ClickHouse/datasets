#!/usr/bin/env python3
"""Emit the published orbit plots as ClickHouse RowBinary.

Columns, in the order three_body_pictures.sql declares them: UInt32 orbit_id,
LowCardinality(String) kind, String filename, UInt32 bytes, String image.

RowBinary rather than a format with escaping, because the payload is PNG: any text format would
have to escape a third of the bytes and the reader would have to unescape them again.
"""
import os
import struct
import sys

REPO, ORBITS = sys.argv[1], sys.argv[2]

# Which directory of the repository each family's pictures live in. The three newer catalogues
# published no pictures at all.
DIRS = {
    "equal_mass_planar": "data",
    "unequal_mass_planar": "unequal-mass-data",
    "free_fall": "free-fall-data",
}

PICTURE, SPHERE = 38, 39      # zero-based columns of orbits.tsv


def varint(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        out.append(b | (0x80 if n else 0))
        if not n:
            return bytes(out)


def s(b):
    return varint(len(b)) + b


out = sys.stdout.buffer
written = 0
for line in open(ORBITS, encoding="utf-8"):
    f = line.rstrip("\n").split("\t")
    d = DIRS.get(f[1])
    if not d:
        continue
    for kind, name in (("real_space", f[PICTURE]), ("shape_sphere", f[SPHERE])):
        if not name:
            continue
        path = os.path.join(REPO, d, name)
        with open(path, "rb") as fh:
            blob = fh.read()
        out.write(struct.pack("<I", int(f[0])) + s(kind.encode()) + s(name.encode())
                  + struct.pack("<I", len(blob)) + s(blob))
        written += 1
print(f"{written} pictures", file=sys.stderr)
