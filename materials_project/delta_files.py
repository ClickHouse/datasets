"""delta_files.py <table url> : the live files of a Delta Lake table, by replaying its _delta_log.

Prints one line per live data file: <path> TAB <size> TAB <numRecords>, sorted by path.

Why not a glob: Materials Project's collections are Delta tables, and a directory listing is not the
table. current-build/collections/insertion-electrodes/ held two parquet files on 2026-11-29, one
of them a stale copy the log had removed - a glob read 13,694 electrodes where the table has 6,847,
every one of them twice. Only the log says which files are live.

Since the end of 2026 a collection is one table for all releases, partitioned by version=YYYY-MM-DD
(and thermo by thermo_type too). Only the newest version's files are printed. Paths in the log are
URL-encoded once more than the object keys are, and are printed as keys.

The record counts come from the `stats` of each `add` action, so the loader can hold what it staged
against a number it did not compute from the same read. Where the log has a checkpoint the earlier
commits may be gone (insertion-electrodes keeps 4 and 5 only), so the replay starts from it;
clickhouse-local reads its Parquet.
"""
import json
import re
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request

UA = {'User-Agent': 'ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)'}


def get(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read().decode()


def checkpoint(url):
    """{path: (size, numRecords or None)} of the live files a checkpoint records."""
    query = ("SELECT add.path AS path, add.size AS size, add.stats AS stats FROM url('%s', Parquet) "
             "WHERE add.path != '' FORMAT JSONEachRow" % url)
    with tempfile.TemporaryDirectory() as d:
        out = subprocess.run(['clickhouse', 'local', '--path', d, '--query', query],
                             check=True, stdout=subprocess.PIPE).stdout.decode()
    live = {}
    for line in out.splitlines():
        r = json.loads(line)
        live[r['path']] = (int(r['size'] or 0), json.loads(r['stats'] or '{}').get('numRecords'))
    return live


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
    points = sorted(k for k in keys if re.search(r'/\d{20}\.checkpoint\.parquet$', k))
    if not points and any('.checkpoint.' in k for k in keys):
        sys.exit(f'{base}: the log has a checkpoint of a kind this does not read')
    live, first = {}, 0
    if points:
        live = checkpoint(f'{bucket}/{points[-1]}')
        first = int(re.search(r'(\d{20})\.checkpoint', points[-1]).group(1)) + 1
    commits = sorted(k for k in keys if re.search(r'/\d{20}\.json$', k))
    commits = [k for k in commits if int(re.search(r'(\d{20})\.json$', k).group(1)) >= first]
    if not commits and not points:
        sys.exit(f'{base}: no Delta log')
    versions = [int(re.search(r'(\d{20})\.json$', k).group(1)) for k in commits]
    if versions != list(range(first, first + len(versions))):
        sys.exit(f'{base}: the log is not contiguous from version {first}: {versions}')
    for k in commits:
        for line in get(f'{bucket}/{k}').splitlines():
            if not line.strip():
                continue
            a = json.loads(line)
            if 'add' in a:
                add = a['add']
                stats = json.loads(add.get('stats') or '{}')
                live[add['path']] = (add.get('size', 0), stats.get('numRecords'))
            elif 'remove' in a:
                live.pop(a['remove']['path'], None)
    if not live:
        sys.exit(f'{base}: no live files')
    releases = {m.group(1) for p in live if (m := re.match(r'version=(\d{4}-\d{2}-\d{2})/', p))}
    if releases:
        live = {p: v for p, v in live.items() if p.startswith(f'version={max(releases)}/')}
    for p in sorted(live):
        if live[p][1] is None:
            sys.exit(f'{base}: {p} has no numRecords in its stats')
        print(urllib.parse.unquote(p), live[p][0], live[p][1], sep='\t')


if __name__ == '__main__':
    main()
