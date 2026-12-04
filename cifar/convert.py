"""CIFAR binary tarball -> RowBinary on stdout, one row per image.

    python3 -I convert.py 10  cifar-10-binary.tar.gz  > cifar10.rowbinary
    python3 -I convert.py 100 cifar-100-binary.tar.gz > cifar100.rowbinary

The tarball is read in place, never extracted. The record layouts are the ones the readme in each
tarball states:

    CIFAR-10   <label: 1 byte> <pixels: 3072 bytes>                          10,000 per batch file
    CIFAR-100  <coarse label: 1 byte> <fine label: 1 byte> <pixels: 3072 bytes>

and the 3,072 pixel bytes are passed through untouched: planar, the 1,024 red values first, then
green, then blue, each plane row-major over 32 x 32.

Output columns, in the order the INSERT names them:

    CIFAR-10   split, batch, batch_index UInt16, id UInt32, label UInt8, label_name, pixels
    CIFAR-100  split, id UInt32, coarse_label UInt8, coarse_label_name, label UInt8, label_name, pixels

Everything the source claims about itself is checked rather than trusted: each batch file must be a
whole number of records and exactly the count expected, every label must index a name, and the
name files must hold exactly 10, 20 and 100 names. A violation exits non-zero before the last row,
so the loader never swaps in a partial table.
"""
import struct
import sys
import tarfile

PIXELS = 32 * 32 * 3

CIFAR10_BATCHES = [("train", f"data_batch_{i}", 10000) for i in range(1, 6)] + [("test", "test_batch", 10000)]
CIFAR100_FILES = [("train", "train", 50000), ("test", "test", 10000)]


def varint(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if n:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


def string(s):
    b = s.encode()
    return varint(len(b)) + b


# pixels is a String column - CREATE TABLE refuses a FixedString over 256 bytes - so in RowBinary
# each image carries its length, 3,072, first.
PIXELS_LEN = varint(PIXELS)


def members(tar):
    """basename -> member, for the regular files of the archive."""
    return {m.name.rsplit("/", 1)[-1]: m for m in tar.getmembers() if m.isfile()}


def names(tar, m, expected):
    # The name files end in blank lines - batches.meta.txt has one name per line and then an
    # empty line or two - so blank lines are dropped, and the count is what is checked.
    lines = [l.strip() for l in tar.extractfile(m).read().decode().splitlines()]
    out = [l for l in lines if l]
    if len(out) != expected:
        sys.exit(f"{m.name}: {len(out)} names, expected {expected}")
    return out


def records(tar, m, size, expected):
    data = tar.extractfile(m).read()
    if len(data) != size * expected:
        sys.exit(f"{m.name}: {len(data)} bytes, expected {expected} records of {size}")
    for i in range(expected):
        yield i, data[i * size:(i + 1) * size]


def cifar10(tar, out):
    ms = members(tar)
    label_names = names(tar, ms["batches.meta.txt"], 10)
    ids = {"train": 0, "test": 0}
    for split, batch, n in CIFAR10_BATCHES:
        for i, r in records(tar, ms[batch + ".bin"], 1 + PIXELS, n):
            label = r[0]
            if label >= 10:
                sys.exit(f"{batch}[{i}]: label {label}")
            out.write(string(split) + string(batch) + struct.pack("<HIB", i, ids[split], label)
                      + string(label_names[label]) + PIXELS_LEN + r[1:])
            ids[split] += 1


def cifar100(tar, out):
    ms = members(tar)
    coarse_names = names(tar, ms["coarse_label_names.txt"], 20)
    fine_names = names(tar, ms["fine_label_names.txt"], 100)
    for split, f, n in CIFAR100_FILES:
        for i, r in records(tar, ms[f + ".bin"], 2 + PIXELS, n):
            coarse, fine = r[0], r[1]
            if coarse >= 20 or fine >= 100:
                sys.exit(f"{f}[{i}]: labels {coarse} / {fine}")
            out.write(string(split) + struct.pack("<IB", i, coarse) + string(coarse_names[coarse])
                      + struct.pack("<B", fine) + string(fine_names[fine]) + PIXELS_LEN + r[2:])


def main():
    kind, path = sys.argv[1], sys.argv[2]
    out = sys.stdout.buffer
    with tarfile.open(path, "r:gz") as tar:
        {"10": cifar10, "100": cifar100}[kind](tar, out)
    out.flush()


main()
