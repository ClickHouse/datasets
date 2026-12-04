"""SVHN cropped digits (format 2) .mat -> RowBinary on stdout, one row per image.

    python3 -E -P convert.py train train_32x32.mat > train.rowbinary

The files are MATLAB 5.0 MAT-files holding two arrays, as the dataset page describes them:

    X  uint8, 32 x 32 x 3 x N    row, column, channel, image - MATLAB's order
    y  uint8, N x 1              1-10, where 10 is the digit zero

The table stores each image the way CIFAR does, so the two can be read by the same queries:
3,072 bytes, planar - the 1,024 red values, then green, then blue - each plane row-major over
32 x 32. That is X transposed to (image, channel, row, column) and flattened.

The label is stored as the digit it shows: the source's 10 becomes 0, and 1-9 stay as they are.
Anything outside 1-10, or an X and a y that disagree on N, exits non-zero.

Output columns, in the order the INSERT names them: split, id UInt32, label UInt8, pixels.
"""
import struct
import sys

import numpy as np
import scipy.io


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


# pixels is a String column - a FixedString over 256 bytes is refused by CREATE TABLE - so in
# RowBinary each image carries its length first.
PIXELS_LEN = varint(3072)


def main():
    split, path = sys.argv[1], sys.argv[2]
    m = scipy.io.loadmat(path)
    X, y = m["X"], m["y"]
    if X.dtype != np.uint8 or X.shape[:3] != (32, 32, 3):
        sys.exit(f"{path}: X is {X.dtype} {X.shape}, expected uint8 32 x 32 x 3 x N")
    n = X.shape[3]
    y = y.reshape(-1)
    if y.shape[0] != n:
        sys.exit(f"{path}: {n} images but {y.shape[0]} labels")
    if y.min() < 1 or y.max() > 10:
        sys.exit(f"{path}: labels outside 1-10: {y.min()}..{y.max()}")
    digits = (y % 10).astype(np.uint8)
    planar = np.ascontiguousarray(X.transpose(3, 2, 0, 1))  # image, channel, row, column
    prefix = varint(len(split.encode())) + split.encode()
    out = sys.stdout.buffer
    for i in range(n):
        out.write(prefix + struct.pack("<IB", i, int(digits[i])) + PIXELS_LEN + planar[i].tobytes())
    out.flush()


main()
