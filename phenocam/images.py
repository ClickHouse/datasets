#!/usr/bin/env python3
"""Streams one directory of PhenoCam images as RowBinary for phenocam_images.

    images.py <site> <infrared 0|1> <utc offset minutes, or ''> <dir>  >  RowBinary

The directory holds <file>.jpg and, where the archive has one, <file>.meta beside it. Columns,
in order: site, infrared, local_time, utc_offset, file, width, height, bytes, meta, image.

The last line on stderr is the tally the loader reads:
    <dir>: <n> images, <bytes> bytes, <m> without meta, <u> skipped
A file is skipped only if its name is not a PhenoCam name for this site or it is not a JPEG;
each skip is named on stderr first, so nothing disappears without a line saying so.
"""
import calendar
import os
import re
import struct
import sys

site, infrared, default_offset, directory = sys.argv[1], sys.argv[2] == "1", sys.argv[3], sys.argv[4]
prefix = site + ("_IR_" if infrared else "_")
name_re = re.compile(r"(\d{4})_(\d{2})_(\d{2})_(\d{2})(\d{2})(\d{2})\.jpg")
# datetime_original="2020-06-01T13:29:07-0500" - the offset is the part worth having
offset_re = re.compile(r"([+-])(\d{2}):?(\d{2})$")
out = sys.stdout.buffer


def varint(n):
    b = bytearray()
    while True:
        byte = n & 0x7F
        n >>= 7
        if n:
            b.append(byte | 0x80)
        else:
            b.append(byte)
            return bytes(b)


def string(s):
    if isinstance(s, str):
        s = s.encode("utf-8", "replace")
    return varint(len(s)) + s


def jpeg_size(data):
    """(width, height) from the first frame header, walking segments; (0, 0) if there is none."""
    i, n = 2, len(data)
    while i + 4 <= n:
        if data[i] != 0xFF:
            return 0, 0
        marker = data[i + 1]
        if marker == 0xFF:          # fill byte
            i += 1
            continue
        if marker in (0xD8, 0x01) or 0xD0 <= marker <= 0xD7:
            i += 2
            continue
        (length,) = struct.unpack(">H", data[i + 2:i + 4])
        if 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC):
            if i + 9 > n:
                return 0, 0
            h, w = struct.unpack(">HH", data[i + 5:i + 9])
            return w, h
        if marker == 0xDA:          # start of scan without a frame header
            return 0, 0
        i += 2 + length
    return 0, 0


def read_meta(path):
    meta = {}
    try:
        with open(path, "rb") as f:
            text = f.read().decode("utf-8", "replace")
    except FileNotFoundError:
        return None
    for line in text.splitlines():
        k, sep, v = line.partition("=")
        k = k.strip()
        if not sep or not k:
            continue
        v = v.strip()
        if len(v) >= 2 and v[0] == '"' and v[-1] == '"':
            v = v[1:-1]
        meta[k] = v
    return meta


images = total = no_meta = skipped = 0
for name in sorted(os.listdir(directory)):
    if not name.endswith(".jpg"):
        continue
    m = name_re.fullmatch(name[len(prefix):]) if name.startswith(prefix) else None
    if not m:
        print(f"skipped {name}: not a {prefix}YYYY_MM_DD_HHMMSS.jpg name", file=sys.stderr)
        skipped += 1
        continue
    with open(os.path.join(directory, name), "rb") as f:
        data = f.read()
    if data[:2] != b"\xff\xd8":
        print(f"skipped {name}: not a JPEG ({len(data)} bytes)", file=sys.stderr)
        skipped += 1
        continue
    y, mo, d, hh, mi, ss = (int(x) for x in m.groups())
    try:
        local_time = calendar.timegm((y, mo, d, hh, mi, ss, 0, 0, 0))
    except (ValueError, OverflowError):
        print(f"skipped {name}: not a valid time", file=sys.stderr)
        skipped += 1
        continue
    meta = read_meta(os.path.join(directory, name[:-4] + ".meta"))
    if meta is None:
        meta = {}
        no_meta += 1
    offset = None
    om = offset_re.search(meta.get("datetime_original", ""))
    if om:
        offset = (int(om.group(2)) * 60 + int(om.group(3))) * (-1 if om.group(1) == "-" else 1)
    elif default_offset != "":
        offset = int(default_offset)
    w, h = jpeg_size(data)

    row = bytearray()
    row += string(site)
    row += b"\x01" if infrared else b"\x00"
    row += struct.pack("<I", local_time)
    row += b"\x01" if offset is None else b"\x00" + struct.pack("<h", offset)
    row += string(name)
    row += struct.pack("<HH", min(w, 65535), min(h, 65535))
    row += struct.pack("<I", len(data))
    row += varint(len(meta))
    for k, v in meta.items():
        row += string(k) + string(v)
    row += string(data)
    out.write(row)
    images += 1
    total += len(data)

out.flush()
print(f"{directory}: {images} images, {total} bytes, {no_meta} without meta, {skipped} skipped",
      file=sys.stderr)
