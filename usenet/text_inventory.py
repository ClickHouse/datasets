#!/usr/bin/env python3
"""item <tab> tarball <tab> size <tab> d1 <tab> d2 <tab> dir, for every .tar.gz in every
textusenet-backup_* item.

Reads the Archive's search result for the item list on stdin, then asks each item for its
file list and for the two storage nodes that hold it. Six of the thirty items hold only
torrent metadata and no data at all; they drop out here.

THE NODE URLS, NOT /download/. `archive.org/download/<item>/<file>` is a 302 to whichever
node the Archive picks, and from this host it picks European ones that frequently will not
accept a connection at all - measured 3 of 4 small tarballs timing out after 30 seconds,
having already been given the redirect. Every item's metadata names its own servers in `d1`
and `d2`, both of which answered in under a second. So the URL is built rather than
followed, and a tarball that fails on one node is retried on the other.

Ordered smallest tarball first, so a run that is interrupted has got through as many
hierarchies as possible - and so that `rec.tar.gz`, which is 42% of the archive on its own,
is the last thing attempted rather than the first.
"""
import json, sys, time, urllib.request

def get(url):
    for attempt in range(6):
        try:
            with urllib.request.urlopen(url, timeout=180) as r:
                return json.load(r)
        except Exception as e:
            if attempt == 5:
                sys.exit('%s: %s' % (url, e))
            time.sleep(5 * (attempt + 1))

items = sorted(d['identifier'] for d in json.load(sys.stdin)['response']['docs'])
rows = []
for item in items:
    meta = get('https://archive.org/metadata/%s' % item)
    servers = meta.get('workable_servers') or [s for s in (meta.get('d1'), meta.get('d2')) if s]
    if not servers:
        print('%s: no servers in its metadata, skipped' % item, file=sys.stderr)
        continue
    d1 = servers[0]
    d2 = servers[1] if len(servers) > 1 else servers[0]
    d = meta.get('dir', '/items/%s' % item)
    for f in meta.get('files', []):
        if f['name'].endswith('.tar.gz'):
            rows.append((item, f['name'], int(f['size']), d1, d2, d))
    time.sleep(0.5)

for item, name, size, d1, d2, d in sorted(rows, key=lambda r: (r[2], r[0], r[1])):
    print('%s\t%s\t%d\t%s\t%s\t%s' % (item, name, size, d1, d2, d))
