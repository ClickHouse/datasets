#!/usr/bin/env python3
"""Small JSON jobs for lib.sh.

    rows.py pending <manifest.jsonl> <done.tsv> <out-dir> [regex]
        one file per binary still to load, <out-dir>/NNNNN.json, oldest first; `regex` (smoke
        tests only) keeps the units whose "<version>/<arch>" it matches. Prints the count.
    rows.py fields <unit.json>
        major, minor, patch, addendum, arch and version, tab-separated.
    rows.py version-row <unit.json> <meta.json> <summary.json>
        the unit's clickhouse_binary_versions row, as one JSONEachRow line (sha256 in hex).
"""
import json
import os
import re
import sys


def main():
    cmd = sys.argv[1]
    if cmd == 'pending':
        manifest, done_path, out_dir = sys.argv[2:5]
        only = re.compile(sys.argv[5]) if len(sys.argv) > 5 and sys.argv[5] else None
        done = set()
        for line in open(done_path, encoding='utf-8'):
            if line.strip():
                v, a = line.rstrip('\n').split('\t')
                done.add((v, a))
        os.makedirs(out_dir, exist_ok=True)
        n = 0
        for line in open(manifest, encoding='utf-8'):
            u = json.loads(line)
            if (u['version'], u['arch']) in done:
                continue
            if only and not only.search(f'{u["version"]}/{u["arch"]}'):
                continue
            n += 1
            with open(os.path.join(out_dir, f'{n:05d}.json'), 'w') as f:
                f.write(line)
        print(n)
    elif cmd == 'fields':
        u = json.load(open(sys.argv[2]))
        print(*u['v'], u['arch'], u['version'], sep='\t')
    elif cmd == 'version-row':
        u, meta, s = (json.load(open(p)) for p in sys.argv[2:5])
        major, minor, patch, addendum = u['v']
        row = dict(version_major=major, version_minor=minor, version_patch=patch,
                   version_addendum=addendum, arch=u['arch'], version=u['version'],
                   source=meta.get('source', u['source']), channels=u['channels'],
                   package=meta.get('package', u['package']), url=meta.get('url', u['url']),
                   package_size=meta.get('size', u['size']), package_digest=meta['digest'],
                   file_name=meta['file_name'], mtime=meta['mtime'])
        row.update({k: v for k, v in s.items() if k != 'ranges' and '.' not in k})
        # The writer lists `sections` and `segments` as one Nested column each, not as flattened
        # `sections.name` arrays, so dotted keys would match nothing and load as empty arrays
        # (found in testing: every row had none). A Nested column reads an array of objects.
        for nested in ('sections', 'segments'):
            fields = [k.split('.', 1)[1] for k in s if k.startswith(nested + '.')]
            columns = [s[f'{nested}.{f}'] for f in fields]
            row[nested] = [dict(zip(fields, values)) for values in zip(*columns)]
        print(json.dumps(row))
    else:
        sys.exit(f'rows.py: unknown command {cmd}')


if __name__ == '__main__':
    main()
