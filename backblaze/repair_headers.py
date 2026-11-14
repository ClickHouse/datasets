#!/usr/bin/env python3
"""Put back the newline Backblaze left out of a daily CSV's header line.

data_Q1_2018.zip contains a file whose header has no line ending, so the first data row is
glued to the last column name and the reader sees a column called `smart_255_raw2/25/18`. With
input_format_skip_unknown_fields = 0 - which is deliberate, because a silently dropped SMART
column is exactly the failure this loader has to notice - that kills the insert for the whole
quarter, and Q1 2018 had already written 523,272 of its rows before stopping.

The split point is not guessable from the glued field alone: `smart_255_raw2/25/18` could be
`smart_255_raw` + `2/25/18` or `smart_255_raw2` + `/25/18`, and a regex picks the wrong one.
It comes from a sibling instead. Backblaze changes the SMART columns between quarters but not
within one, so another file in the same archive has the same header written properly, and the
glued field must begin with that header's last column name.
"""
import os
import sys


def header_of(path):
    with open(path, 'r', encoding='utf-8', errors='surrogateescape', newline='') as f:
        return f.readline().rstrip('\r\n').split(',')


def is_clean(fields):
    return all(v.isidentifier() for v in fields)


repaired = 0
for root, _, files in os.walk(sys.argv[1]):
    csvs = sorted(f for f in files if f.endswith('.csv'))
    if not csvs:
        continue
    reference = next((header_of(os.path.join(root, f)) for f in csvs
                      if is_clean(header_of(os.path.join(root, f)))), None)
    if reference is None:
        continue
    for fn in csvs:
        path = os.path.join(root, fn)
        fields = header_of(path)
        if is_clean(fields):
            continue
        glued = len(reference) - 1
        if len(fields) <= glued or not fields[glued].startswith(reference[glued]):
            print(f'{fn}: header is malformed in a way this does not understand: '
                  f'{fields[glued] if len(fields) > glued else fields[-1]!r}', file=sys.stderr)
            continue
        tail = fields[glued][len(reference[glued]):]
        header = fields[:glued] + [reference[glued]]
        data = [tail] + fields[glued + 1:]
        with open(path, 'r+', encoding='utf-8', errors='surrogateescape', newline='') as f:
            f.readline()
            rest = f.read()
            f.seek(0)
            f.write(','.join(header) + '\n' + ','.join(data) + '\n' + rest)
            f.truncate()
        repaired += 1
        print(f'repaired the header of {fn}: {reference[glued]!r} had {tail!r} glued to it',
              file=sys.stderr)

print(repaired)
