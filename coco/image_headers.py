"""Reads the header of every image in a COCO image zip.

    python3 -I image_headers.py <images.zip>  >  headers.tsv

Prints one line per .jpg member: file name, format, width, height, number of colour components,
and whether the image is progressive (JPEG) or interlaced (PNG).

Format, because the name is not a promise: train2017/000000320612.jpg is a PNG, and so are
unlabeled2017/000000286535.jpg and 000000347614.jpg. Everything else is a JPEG, whose size comes
from the SOFn segment, found by walking the marker segments from the start of the file - not by searching for FF C0, which also matches inside an EXIF thumbnail,
whose own frame header sits in APP1 ahead of the real one.

A file that is neither, or whose segments run out before a frame header, is printed as format
'unknown' with zeros, so the loader can count it rather than lose it.
"""
import struct
import sys
import zipfile

# SOF0..SOF15 except DHT (C4), JPG (C8) and DAC (CC), which share the range.
SOF = {0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF}
PROGRESSIVE = {0xC2, 0xC6, 0xCA, 0xCE}
PNG = b'\x89PNG\r\n\x1a\n'
# PNG colour type -> channels: greyscale, RGB, palette, greyscale + alpha, RGBA.
PNG_CHANNELS = {0: 1, 2: 3, 3: 3, 4: 2, 6: 4}
UNKNOWN = ('unknown', 0, 0, 0, 0)


def jpeg(f):
    while True:
        b = f.read(1)
        if not b:
            return UNKNOWN
        if b != b'\xff':
            continue
        m = f.read(1)
        while m == b'\xff':          # fill bytes
            m = f.read(1)
        if not m:
            return UNKNOWN
        m = m[0]
        if m in (0xD8, 0x01) or 0xD0 <= m <= 0xD7:   # no length field
            continue
        if m == 0xD9:                # end of image before any frame
            return UNKNOWN
        n = f.read(2)
        if len(n) < 2:
            return UNKNOWN
        length = struct.unpack('>H', n)[0]
        if m in SOF:
            h = f.read(6)
            if len(h) < 6:
                return UNKNOWN
            _, height, width, comps = struct.unpack('>BHHB', h)
            return 'jpeg', width, height, comps, int(m in PROGRESSIVE)
        f.seek(length - 2, 1)


def header(f):
    start = f.read(8)
    if start[:2] == b'\xff\xd8':
        f.seek(2)
        return jpeg(f)
    if start == PNG:
        ihdr = f.read(25)            # length, 'IHDR', 13 bytes of header, CRC
        if len(ihdr) < 21 or ihdr[4:8] != b'IHDR':
            return UNKNOWN
        width, height, _, colour, _, _, interlace = struct.unpack('>IIBBBBB', ihdr[8:21])
        return 'png', width, height, PNG_CHANNELS.get(colour, 0), int(interlace == 1)
    return UNKNOWN


def main():
    with zipfile.ZipFile(sys.argv[1]) as z:
        out = sys.stdout
        for i in z.infolist():
            if not i.filename.endswith('.jpg'):
                continue
            with z.open(i) as f:
                fmt, w, h, c, p = header(f)
            out.write('%s\t%s\t%d\t%d\t%d\t%d\n' % (i.filename.rsplit('/', 1)[-1], fmt, w, h, c, p))


if __name__ == '__main__':
    main()
