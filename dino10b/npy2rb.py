#!/usr/bin/env python3
"""One ground-truth .npy to ClickHouse RowBinary.

The files are plain (100000, 10) int64 arrays: query by rank, holding ids into the base
vectors. numpy reads the 128-byte header so that this does not have to.

Columns, in the order dino10b_ground_truth.sql declares them: UInt64 subset, UInt32 query_id,
UInt8 rank, UInt64 neighbour.
"""
import struct
import sys

import numpy as np

path, subset = sys.argv[1], int(sys.argv[2])
a = np.load(path)
if a.ndim != 2 or a.shape[1] != 10:
    raise SystemExit(f"{path}: expected (n, 10), got {a.shape}")
if (a < 0).any():
    raise SystemExit(f"{path}: negative neighbour id")

out = sys.stdout.buffer
head = struct.pack("<Q", subset)
for q in range(a.shape[0]):
    row = a[q]
    qid = struct.pack("<I", q)
    for r in range(10):
        out.write(head + qid + bytes([r + 1]) + struct.pack("<Q", int(row[r])))
print(a.shape[0] * 10, file=sys.stderr)
