"""delta_files.py <table url> : the live files of a Delta Lake table, by replaying its _delta_log.

Prints one line per live data file: <path> TAB <size> TAB <numRecords>, sorted by path.

Why not a glob: Materials Project's collections are Delta tables, and a directory listing is not the
table. current-build/collections/insertion-electrodes/ held two parquet files on 2026-11-29, one
of them a stale copy the log had removed - a glob read 13,694 electrodes where the table has 6,847,
every one of them twice. Only the log says which files are live.

The record counts come from the `stats` of each `add` action, so the loader can hold what it staged
against a number it did not compute from the same read. Checkpoints (*.checkpoint.parquet) are not
read: MP's tables are rewritten whole by delta-rs and have never had one; if one ever appears the
JSON commits after it are still complete on their own only if no earlier commit was cleaned up, so
this refuses rather than guesses.
"""
import json
import re
import sys
import urllib.request

UA = {'User-Agent': 'ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)'}


def get(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read().decode()


def main():
    base = sys.argv[1].rstrip('/')
    m = re.match(r'(https://[^/]+)/(.*)', base)
    if not m:
        sys.exit(f'not a bucket url: {base}')
    bucket, prefix = m.groups()
    keys, token = [], None
    while True:
        q = f'{bucket}/?list-type=2&prefix={prefix}/_delta_log/'
        if token:
            q += '&continuation-token=' + urllib.request.quote(token, safe='')
        listing = get(q)
        keys += re.findall(r'<Key>([^<]*)</Key>', listing)
        t = re.search(r'<NextContinuationToken>([^<]*)</NextContinuationToken>', listing)
        if not t:
            break
        token = t.group(1)
    if any(k.endswith('.checkpoint.parquet') for k in keys):
        sys.exit(f'{base}: the log has a checkpoint; replaying JSON commits alone is not safe')
    commits = sorted(k for k in keys if re.search(r'/\d{20}\.json$', k))
    if not commits:
        sys.exit(f'{base}: no Delta log')
    versions = [int(re.search(r'(\d{20})\.json$', k).group(1)) for k in commits]
    if versions != list(range(len(versions))):
        sys.exit(f'{base}: the log is not contiguous from version 0: {versions}')
    live = {}
    for k in commits:
        for line in get(f'{bucket}/{k}').splitlines():
            if not line.strip():
                continue
            a = json.loads(line)
            if 'add' in a:
                add = a['add']
                stats = json.loads(add.get('stats') or '{}')
                if 'numRecords' not in stats:
                    sys.exit(f'{base}: {add["path"]} has no numRecords in its stats')
                live[add['path']] = (add.get('size', 0), stats['numRecords'])
            elif 'remove' in a:
                live.pop(a['remove']['path'], None)
    if not live:
        sys.exit(f'{base}: no live files')
    for p in sorted(live):
        print(p, live[p][0], live[p][1], sep='\t')


if __name__ == '__main__':
    main()
