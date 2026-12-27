#!/usr/bin/env python3
"""Cuts the files that are not loaded yet into batches, one insert each, in the order of tables.tsv.

    plan.py <tables.tsv> <files.tsv> <loaded.tsv> <plan directory> <bytes> <files>

AEMO_TABLES=aemo_dispatchload,...  only these tables       AEMO_SCOPE=core  only the first pass
AEMO_FROM=2026_10 AEMO_TO=2026_11  only these months
"""
import collections, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mapping import table_of  # noqa: E402

tables, files, loaded, out, max_bytes, max_files = sys.argv[1:7]
max_bytes, max_files = int(max_bytes), int(max_files)
only = set(filter(None, os.environ.get('AEMO_TABLES', '').split(',')))
scope, first, last = os.environ.get('AEMO_SCOPE', ''), os.environ.get('AEMO_FROM', ''), os.environ.get('AEMO_TO', '9')
order = [l.rstrip('\n').split('\t') for l in open(tables)]
known = {t[1]: t[0] for t in order}
done = {tuple(l.rstrip('\n').split('\t')) for l in open(loaded)}
todo, new = collections.defaultdict(list), set()
for l in open(files):
    p = l.rstrip('\n').split('\t')
    t = table_of(p[1], p[2], p[0])
    if t is None: continue
    if t not in known:
        new.add(t)
        continue
    if (known[t], p[0], p[1], p[3], p[4]) not in done and first <= p[0] <= last: todo[t].append(l)
if new: print('WARNING: tables AEMO has added, run tools/generate.py:', *sorted(new), file=sys.stderr)
n = 0
for name, t, sc, *_ in order:
    if only and name not in only or scope and sc != scope: continue
    batch, size = [], 0
    def flush():
        global n
        if batch:
            n += 1
            open(f'{out}/{n:06}.{name}', 'w').writelines(batch)
    for l in sorted(todo[t]):
        b = int(l.split('\t')[8])
        if batch and (size + b > max_bytes or len(batch) >= max_files):
            flush(); batch, size = [], 0
        batch.append(l); size += b
    flush()
print(n)
