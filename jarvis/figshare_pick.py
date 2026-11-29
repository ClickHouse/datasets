"""figshare_pick.py <article id> <file name regex>: the newest file of a figshare article that matches.

Prints: <file id> TAB <name> TAB <size> TAB <md5> TAB <download url>

JARVIS publishes each dataset as a figshare article and each new release as another file in it
(jdft_3d-12-12-2022.json.zip, then jdft_3d-9-24-2025.json.zip), so "the newest matching file" is
the current release; figshare file ids only grow. jarvis-tools pins file ids in its source, which
lags: on 2026-11-29 its GitHub master still named the 2022 dft_3d file while PyPI's 2026.6.12 had
moved to 2025. Asking figshare directly needs neither.
"""
import json
import re
import sys
import urllib.error
import urllib.request

UA = {'User-Agent': 'ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)'}


def main():
    article, pattern = sys.argv[1], re.compile(sys.argv[2])
    req = urllib.request.Request(f'https://api.figshare.com/v2/articles/{article}', headers=UA)
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            d = json.load(r)
    except urllib.error.HTTPError as e:
        sys.exit(f'figshare article {article}: HTTP {e.code}')
    files = [f for f in d.get('files', []) if pattern.search(f['name'])]
    if not files:
        sys.exit(f'figshare article {article}: no file matches {pattern.pattern}')
    f = max(files, key=lambda f: f['id'])
    md5 = f.get('computed_md5') or f.get('supplied_md5') or ''
    print(f['id'], f['name'], f['size'], md5, f['download_url'], sep='\t')


if __name__ == '__main__':
    main()
