"""Parses the UMass BitTorrent tracker snapshots into three TSV files.

    python3 -I parse.py <directory of <YYYYMMDDhhmmss>.tar.gz> <output directory>

Each snapshot tarball is a wget mirror of two trackers' statistics pages, taken every 30 minutes:
index.php (the torrent list), stats.php?info_hash=<h> (the peers of one torrent) and
stats.php?peer_id=<p> (one peer; on alluvion.org it names the hashed IP address, "ipid").

Writes, one line per row, tab-separated, with \\N for NULL:
    listings.tsv  tracker snapshot server_time info_hash size uploaded complete incomplete
    sessions.tsv  tracker snapshot server_time info_hash torrent_size is_complete rank peer_id
                  remaining downloaded uploaded connected ipid
    pages.tsv     tracker snapshot kind count      (pages read, to check against the tarballs)

The members are read straight out of the tarballs and never written to disk. Anything that does
not look like the pages this was written against is an error, not a skipped row: the run fails
with the file and the reason.
"""
import html
import os
import re
import sys
import tarfile
from datetime import datetime
from multiprocessing import Pool

UNITS = {'B': 1, 'KB': 1024, 'MB': 1024 ** 2, 'GB': 1024 ** 3, 'TB': 1024 ** 4}
ROW = re.compile(r'<tr\b', re.I)
CELL = re.compile(r'<td\b([^>]*)>(.*?)(?=<td\b|</td>|<tr\b|</tr>|</table>|$)', re.I | re.S)
CLASS = re.compile(r'class="([^"]*)"')
HREF = re.compile(r'href="stats\.php\?(peer_id|info_hash)=([^"]*)"')
SERVER_TIME = re.compile(r'Current server time:\s*([A-Z][a-z]{2} \d{1,2}, \d{4} \d{2}:\d{2}:\d{2})')
SHOWING_TORRENT = re.compile(r'Showing information for ([0-9a-f]{40}) \(([^)]*)\)')
IPID = re.compile(r'Showing information for a single peer(?: \(ipid=([0-9a-f]{40})\))?')
TRACKERS = {'alluvion': 'www.alluvion.org', 'crapness': 'www.crapness.com'}


class Bad(Exception):
    pass


def text(s):
    s = re.sub(r'<[^>]*>', '', s)
    s = html.unescape(s).replace('\xa0', ' ')
    return re.sub(r'\s+', ' ', s).strip()


def size(s):
    m = re.fullmatch(r'(\d+(?:\.\d+)?) ?(B|KB|MB|GB|TB)', s)
    if not m:
        raise Bad(f'size {s!r}')
    return str(round(float(m.group(1)) * UNITS[m.group(2)]))


def period(s):
    # '1h 0m 1s'. When a tracker's clock went back (crapness.com when daylight saving ended on
    # 2003-10-26; alluvion.org when its clock was reset around 2003-10-31) a session could have
    # started "in the future". The tracker formats that negative duration by floor division, so
    # only the leading part carries the sign: '-1d 23h 32m 34s' is -86400 + 84754 = -1646 seconds.
    if not re.fullmatch(r'-?(\d+[dhms] ?)+', s):
        raise Bad(f'time period {s!r}')
    mult = {'d': 86400, 'h': 3600, 'm': 60, 's': 1}
    return str(sum(int(n) * mult[u] for n, u in re.findall(r'(-?\d+)([dhms])', s)))


def when(s):
    try:
        return datetime.strptime(s, '%b %d, %Y %H:%M:%S').strftime('%Y-%m-%d %H:%M:%S')
    except ValueError:
        raise Bad(f'date {s!r}')


def rows(page):
    """[(cells)] with each cell (class, href kind, href value, text)."""
    out = []
    for chunk in ROW.split(page)[1:]:
        cells = []
        for attrs, body in CELL.findall(chunk):
            c = CLASS.search(attrs)
            h = HREF.search(body)
            cells.append((c.group(1) if c else '', h.group(1) if h else '', h.group(2) if h else '', text(body)))
        out.append(cells)
    return out


def server_time(page):
    m = SERVER_TIME.search(page)
    return when(m.group(1)) if m else '\\N'


def parse_index(page, tracker, snap, out):
    if gone(page):
        return gone(page)
    st = server_time(page)
    n = 0
    for cells in rows(page):
        if not cells or cells[0][0] != 'infohash':
            continue
        if len(cells) < 5 or [c[0] for c in cells[1:5]] != ['size', 'uploaded', 'number', 'number']:
            raise Bad(f'index row {cells!r}')
        h = cells[0][3]
        if not re.fullmatch(r'[0-9a-f]{40}', h):
            raise Bad(f'info_hash {h!r}')
        if not (cells[3][3].isdigit() and cells[4][3].isdigit()):
            raise Bad(f'counts {cells!r}')
        out.write('\t'.join([tracker, snap, st, h, size(cells[1][3]), when(cells[2][3]),
                             cells[3][3], cells[4][3]]) + '\n')
        n += 1
    return n


def parse_torrent(page, tracker, snap, ipids, out):
    if gone(page):
        return gone(page)
    st = server_time(page)
    m = SHOWING_TORRENT.search(text(page))
    if not m:
        raise Bad('no "Showing information for <info_hash>"')
    h, tsize = m.group(1), size(m.group(2))
    section = None
    n = 0
    for cells in rows(page):
        if not cells:
            continue
        cls = cells[0][0]
        if cls.startswith('completes_') or cls.startswith('incompletes_'):
            section = cls.split('_')[0]
            continue
        if cls != 'number' or cells[0][1] != 'peer_id':
            continue
        if section is None:
            raise Bad('a peer row before any section header')
        periods = [c[3] for c in cells if c[0] == 'time_period']
        # completes: downloaded uploaded; incompletes: remaining downloaded uploaded - the size
        # cells before the time connected. crapness adds an "avg upload" rate (B/S, or n/a) as a
        # further size cell after it, which is derived and left out.
        cut = next((i for i, c in enumerate(cells) if c[0] == 'time_period'), len(cells))
        sizes = [c[3] for c in cells[:cut] if c[0] == 'size']
        if section == 'completes':
            if len(sizes) != 2:
                raise Bad(f'complete row {cells!r}')
            remaining, downloaded, uploaded = '0', size(sizes[0]), size(sizes[1])
        else:
            if len(sizes) != 3:
                raise Bad(f'incomplete row {cells!r}')
            remaining, downloaded, uploaded = size(sizes[0]), size(sizes[1]), size(sizes[2])
        if len(periods) != 1 or not cells[0][3].isdigit():
            raise Bad(f'peer row {cells!r}')
        pid = cells[0][2]
        out.write('\t'.join([tracker, snap, st, h, tsize, '1' if section == 'completes' else '0',
                             cells[0][3], pid, remaining, downloaded, uploaded, period(periods[0]),
                             ipids.get(pid, '\\N')]) + '\n')
        n += 1
    return n


NOT_FOUND = re.compile(r'Could not find (peer_id|info_hash)\.|is not being tracked here\.')
PHP_ERROR = re.compile(r'<b>(Fatal error|Warning|Parse error)</b>:|^(Fatal error|Warning): ', re.M)


def gone(page):
    """The reason a page holds no data, or None: an empty file (wget got nothing), a peer or
    torrent that had left the tracker by the time wget asked for it, or a PHP error page."""
    if not page.strip():
        return 'empty'
    if NOT_FOUND.search(page):
        return 'not_found'
    if 'There was a problem connecting to the database' in page:
        return 'db_error'
    if PHP_ERROR.search(page) and ('Current server time' not in page or 'Showing information' not in page):
        return 'php_error'
    # Every complete page ends with the server time; one without it is a partial download, and
    # a partial peer list must not pass for a whole one.
    if 'Current server time' not in page:
        return 'truncated'
    return None


def peer_ipids(page):
    """peer_id -> ipid for every session listed on an alluvion peer page."""
    if gone(page):
        return gone(page)
    m = IPID.search(page)
    if not m:
        raise Bad('not a peer page')
    if not m.group(1):
        return {}
    ipid = m.group(1)
    found = {}
    for cells in rows(page):
        if len(cells) >= 2 and cells[0][0] == 'infohash' and cells[1][0] == 'infohash':
            found[cells[1][3]] = ipid
    return found


def one(path):
    """Parses one snapshot. Returns its listing and session lines, page counts, and the pages that
    could not be parsed (each is skipped whole, never kept in part)."""
    import io
    snap_name = os.path.basename(path)[:14]
    snap = datetime.strptime(snap_name, '%Y%m%d%H%M%S').strftime('%Y-%m-%d %H:%M:%S')
    counts, malformed = {}, []
    with tarfile.open(path) as t:
        pages = {}  # (tracker, kind) -> [(name, member)]
        for m in t:
            if not m.isfile():
                continue
            parts = m.name.split('/')
            if len(parts) == 3 and parts[0] == snap_name and parts[1] in TRACKERS and parts[2] == 'wget.log':
                continue
            if len(parts) != 4 or parts[0] != snap_name or parts[1] not in TRACKERS or parts[2] != TRACKERS[parts[1]]:
                raise Bad(f'{path}: unexpected member {m.name!r}')
            tracker, name = parts[1], parts[3]
            if name in ('style.css', 'about.php'):
                continue
            kind = 'index' if name == 'index.php' else name.split('=')[0].replace('stats.php?', '')
            if kind not in ('index', 'info_hash', 'peer_id'):
                raise Bad(f'{path}: unexpected page {m.name!r}')
            pages.setdefault((tracker, kind), []).append((m.name, m))

        def bump(tracker, key, n=1):
            counts[(tracker, key)] = counts.get((tracker, key), 0) + n

        def run(tracker, kind, name, m, fn):
            """fn(page, buf) -> rows or a reason string. Rows go out only if the page parsed whole."""
            buf = io.StringIO()
            try:
                k = fn(t.extractfile(m).read().decode('latin-1'), buf)
            except Bad as e:
                malformed.append((tracker, snap, name.split('/', 3)[3], str(e)[:300]))
                bump(tracker, kind + '_malformed')
                return None
            if isinstance(k, str):
                bump(tracker, kind + '_' + k)
                return None
            return k, buf.getvalue()

        lo, so = io.StringIO(), io.StringIO()
        for tracker in TRACKERS:
            ipids = {}
            for name, m in pages.get((tracker, 'peer_id'), []):
                found = {}
                def peer(page, buf):
                    r = peer_ipids(page)
                    if isinstance(r, str):
                        return r
                    found.update(r)
                    return 0
                if run(tracker, 'peer_id', name, m, peer) is not None:
                    ipids.update(found)
            bump(tracker, 'peer_id', len(pages.get((tracker, 'peer_id'), [])))
            for name, m in pages.get((tracker, 'index'), []):
                r = run(tracker, 'index', name, m, lambda page, buf: parse_index(page, tracker, snap, buf))
                if r is not None:
                    bump(tracker, 'listing_rows', r[0])
                    lo.write(r[1])
            bump(tracker, 'index', len(pages.get((tracker, 'index'), [])))
            for name, m in pages.get((tracker, 'info_hash'), []):
                r = run(tracker, 'info_hash', name, m, lambda page, buf: parse_torrent(page, tracker, snap, ipids, buf))
                if r is not None:
                    bump(tracker, 'session_rows', r[0])
                    so.write(r[1])
            bump(tracker, 'info_hash', len(pages.get((tracker, 'info_hash'), [])))
    return path, lo.getvalue(), so.getvalue(), counts, malformed


def main():
    src, dst = sys.argv[1], sys.argv[2]
    files = sorted(os.path.join(src, f) for f in os.listdir(src) if re.fullmatch(r'\d{14}\.tar\.gz', f))
    os.makedirs(dst, exist_ok=True)
    with open(os.path.join(dst, 'listings.tsv'), 'w') as lo, \
         open(os.path.join(dst, 'sessions.tsv'), 'w') as so, \
         open(os.path.join(dst, 'malformed.tsv'), 'w') as mo, \
         open(os.path.join(dst, 'pages.tsv'), 'w') as po, Pool(int(os.environ.get('PARSE_JOBS', '24'))) as pool:
        for path, l, s, counts, malformed in pool.imap(one, files, chunksize=4):
            lo.write(l)
            so.write(s)
            for row in malformed:
                mo.write('\t'.join(x.replace('\t', ' ').replace('\n', ' ') for x in row) + '\n')
            snap = datetime.strptime(os.path.basename(path)[:14], '%Y%m%d%H%M%S').strftime('%Y-%m-%d %H:%M:%S')
            for (tracker, kind), n in sorted(counts.items()):
                po.write(f'{tracker}\t{snap}\t{kind}\t{n}\n')
    print(f'parsed {len(files)} snapshots', file=sys.stderr)


if __name__ == '__main__':
    main()
