#!/usr/bin/env python3
"""Convert SpotLake's placement-score pickles to TSV on stdout.

The reference streams in the FGCS artifact are gzipped pandas DataFrames, one per
(cloud, timestamp, target capacity), which ClickHouse cannot read - so this is the
narrowest possible bridge: read the frame, emit the nine columns spot_placement_scores
wants, and let the server do everything else.

Paths look like  .../premerge-2025-06/<cloud>/YYYY-MM/DD/HH-MM_sps_<N>.pkl.gz
and BOTH the timestamp and the target capacity are taken from the path. AWS's frames
carry no time column at all, and where Azure's does, it agrees with the path - the same
reason the CSV loader next door reads the path rather than trusting a column to exist.

Usage:  find <dir> -name '*.pkl.gz' | sps_to_tsv.py <cloud> <source> [workers]
"""
import gzip
import os
import pickle
import re
import signal
import sys
from multiprocessing import Pool

PATH_RE = re.compile(r"/(\d{4})-(\d{2})/(\d{2})/(\d{2})-(\d{2})_sps_(\d+)\.pkl\.gz$")

# Azure's own stream spells the score in words in some files and in numbers in others.
WORDS = {"High": 3, "Medium": 2, "Low": 1}


def clean(v):
    """TSV has no escape for a tab or a newline inside a field, so remove them."""
    return str(v).replace("\t", " ").replace("\n", " ").replace("\r", " ")


def convert(path):
    m = PATH_RE.search(path)
    if not m:
        return ""
    y, mo, d, hh, mm, cap = m.groups()
    when = f"{y}-{mo}-{d} {hh}:{mm}:00"
    try:
        with gzip.open(path, "rb") as fh:
            df = pickle.load(fh)
    except Exception as e:                      # a truncated member is not worth a failed load
        print(f"{path}: {e}", file=sys.stderr)
        return ""

    cols = set(df.columns)
    score_col = "SPS" if "SPS" in cols else "Score"
    if score_col not in cols:
        return ""
    # AWS calls it AZ and fills it with an availability zone ID; Azure calls it
    # AvailabilityZone and fills it with '1', '2', '3' or 'Single'. BOTH ARE REAL AND BOTH ARE
    # PART OF WHAT MAKES A ROW UNIQUE - an earlier version of this read only AWS's column and
    # hard-coded Azure's zone to empty, because the first three rows of the file it was written
    # against happened to say 'Single'. That collapsed 146,169 Azure rows per file onto 61,078
    # keys and the ReplacingMergeTree silently ate the rest.
    zone_col = "AZ" if "AZ" in cols else ("AvailabilityZone" if "AvailabilityZone" in cols else None)
    has_tier = "InstanceTier" in cols

    out = []
    for row in df.itertuples(index=False):
        score = getattr(row, score_col)
        score = WORDS.get(score, -1) if isinstance(score, str) else int(score)
        zone = clean(getattr(row, zone_col)) if zone_col else ""
        tier = clean(getattr(row, "InstanceTier")) if has_tier else ""
        out.append(
            f"{CLOUD}\t{clean(row.Region)}\t{zone}\t{clean(row.InstanceType)}\t{tier}\t"
            f"{cap}\t{score}\t{when}\t{SOURCE}\n"
        )
    return "".join(out)


def init(cloud, source):
    global CLOUD, SOURCE
    CLOUD, SOURCE = cloud, source


if __name__ == "__main__":
    # Die quietly when the reader goes away instead of raising BrokenPipeError, which under
    # `set -o pipefail` would take the whole loader down with exit 141.
    signal.signal(signal.SIGPIPE, signal.SIG_DFL)
    cloud, source = sys.argv[1], sys.argv[2]
    workers = int(sys.argv[3]) if len(sys.argv) > 3 else min(8, os.cpu_count() or 1)
    paths = [line.strip() for line in sys.stdin if line.strip()]
    init(cloud, source)
    write = sys.stdout.write
    if workers > 1:
        with Pool(workers, initializer=init, initargs=(cloud, source)) as pool:
            for chunk in pool.imap(convert, paths, chunksize=4):
                write(chunk)
    else:
        for p in paths:
            write(convert(p))
