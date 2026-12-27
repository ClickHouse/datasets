#!/usr/bin/env python3
"""Does a table's key tell apart all the different rows of a file? A ReplacingMergeTree silently drops the ones
it does not. Reads files from the archive again and counts whole rows, different rows and different keys.

    key_check.py <keys.tsv> <files.tsv> <work dir> [<parallel>]

keys.tsv   table, sorting key (from system.tables)
files.tsv  table, then a line of tools/inventory.py
Prints a line per file: table, month, file, rows, different rows, different keys, LOST or ok, and the columns that
differ between rows of one key with the number of keys they differ in."""
import os, re, subprocess, sys, threading, types
from concurrent.futures import ThreadPoolExecutor

here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, '..', 'load.py')).read().split('\ntry:\n    main()')[0]
load = types.ModuleType('load'); exec(src, load.__dict__)
lock = threading.Lock()


def check(n, table, key, row, work):
    d = os.path.join(work, str(n)); os.makedirs(d)
    path = os.path.join(d, 'f.zip')
    try:
        load.download(row, path)
        load.repair_header(path)
        head = subprocess.run(f"unzip -p '{path}' 2>/dev/null | head -2 | tail -1", shell=True, capture_output=True, text=True).stdout
        cols = [c.strip().strip('"').lower() for c in head.strip().split(',')][4:]
        cols = [c or f'unnamed{i}' for i, c in enumerate(cols)]
        key = re.sub(r'(?<![\w])-1(?!\w)', "'-1'", key)
        absent = [w for w in dict.fromkeys(re.findall(r'[a-z_][a-z_0-9]*', key)) if w not in cols and f'{w}(' not in key]
        expr = ', '.join([f"'' AS `{a}`" for a in absent])
        structure = 'x0 String, x1 String, x2 String, x3 String, ' + ', '.join(f'`{c}` Nullable(String)' for c in cols)
        def q(sql):
            return subprocess.run(f"unzip -p '{path}' 2>/dev/null | clickhouse local --path '{d}/chl' --max_threads 4 --input-format CSV "
                "--input_format_csv_allow_variable_number_of_columns 1 --input_format_csv_trim_whitespaces 0 --structure \"$S\" --query \"$Q\"",
                shell=True, capture_output=True, text=True, env={**os.environ, 'S': structure, 'Q': sql})
        w = (expr + ', ') if expr else ''
        whole = 'cityHash64(' + ', '.join(f"ifNull(`{c}`, '')" for c in cols) + ')'
        r = q(f"SELECT {w}count(), uniqExact({whole}), uniqExact(tuple({key})) FROM table WHERE x0 = 'D' FORMAT TSV")
        if r.returncode: raise IOError(r.stderr[:300])
        rows, diff, keys = map(int, r.stdout.rstrip('\n').split('\t')[len(absent):])
        why = ''
        if diff != keys:
            u = ', '.join(f"countIf(u{i})" for i in range(len(cols)))
            i = ', '.join(f"uniqExact(ifNull(`{c}`, '')) > 1 AS u{j}" for j, c in enumerate(cols))
            r = q(f"SELECT {u} FROM (SELECT {i} FROM (SELECT *{', ' + expr if expr else ''} FROM table WHERE x0 = 'D') GROUP BY {key} HAVING uniqExact({whole}) > 1) FORMAT TSV")
            why = ' '.join(f'{c}={v}' for c, v in zip(cols, r.stdout.split()) if v != '0') if not r.returncode else r.stderr[:300].replace('\n', ' ')
        out = [table, row[0], row[3], rows, diff, keys, 'ok' if diff == keys else 'LOST', why]
    except Exception as e:
        out = [table, row[0], row[3], 0, 0, 0, 'FAILED', str(e)[:300].replace('\n', ' ')]
    subprocess.run(['find', d, '-type', 'f', '-delete'])
    with lock: print(*out, sep='\t', flush=True)


def main():
    keys = dict(l.rstrip('\n').split('\t') for l in open(sys.argv[1]))
    files = [l.rstrip('\n').split('\t') for l in open(sys.argv[2])]
    with ThreadPoolExecutor(int(sys.argv[4]) if len(sys.argv) > 4 else 4) as p:
        for n, (t, *row) in enumerate(files): p.submit(check, n, t, keys[t], row, sys.argv[3])


main()
