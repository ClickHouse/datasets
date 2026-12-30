#!/usr/bin/env bash
# Installs the website's HTTP handlers on a ClickHouse server.
#
#   site/install-handlers.sh                 the reader on $SITE_URL (default localhost:8223)
#   SITE_URL=http://host:8123 site/install-handlers.sh
#   SITE_USER=default SITE_DEFINER=datasets_site SITE_QUERY_USER=datasets SITE_URL=... site/install-handlers.sh
#                                            a server where an anonymous request is not an
#                                            administrator, such as play.clickhouse.com
#
# SITE_USER (and SITE_PASSWORD) is who installs; unset, the server's own default applies.
# SITE_DEFINER is who the handlers run as; unset, whoever installs. It matters where visitors have
# readonly = 1: that carries over into the handler, whose SETTINGS are then allowed only if the
# definer has them CHANGEABLE_IN_READONLY. See "Serving it from a shared server" in site/README.md.
#
# SITE_QUERY_USER is who the visitors' queries run as; unset, the server's default for an anonymous
# request. A user of its own gives the website its own share of the server's CPU.
#
# SITE_CANONICAL is the address the pages give as their own to search engines and in previews,
# whichever name they were requested by; the default is https://trillionrows.com.
#
# The preview cards are drawn here (site/cards.py), which takes Pillow: apt install python3-pil.
#
# Handlers are server-local objects rather than data, so they are not published with the
# datasets; whichever server is to serve the site runs this. It also uploads site/static/* into a
# local `site.assets` table on that server, because the files the handlers serve are server-local
# for the same reason - which is what keeps a stylesheet change from needing a republish of the
# whole database. The pages read datasets.site_datasets / site_tables / site_queries for the
# metadata, so the server does have to have the published database attached.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
SITE_URL="${SITE_URL:-http://localhost:8223}"

# One statement at a time: the HTTP interface takes a single query per request.
python3 - "$SITE_URL" <<'PY'
import glob, json, os, re, sys, urllib.parse, urllib.request
sys.path.insert(0, 'site')
import cards    # first, so that a machine without Pillow fails before anything is changed
url = sys.argv[1]
sql = open('site/handlers/site.sql').read()

headers = {}
if os.environ.get('SITE_USER'):
    headers['X-ClickHouse-User'] = os.environ['SITE_USER']
    if os.environ.get('SITE_PASSWORD'):
        headers['X-ClickHouse-Key'] = os.environ['SITE_PASSWORD']

site = os.environ.get('SITE_CANONICAL', 'https://trillionrows.com').rstrip('/')
if not re.fullmatch(r'https?://[A-Za-z0-9.:-]+', site):
    sys.exit('SITE_CANONICAL is not an address: ' + site)
sql = sql.replace('__SITE__', site)

definer = os.environ.get('SITE_DEFINER')
if definer:
    if not re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]*', definer):
        sys.exit('SITE_DEFINER is not a plain user name: ' + definer)
    sql = sql.replace('DEFINER = CURRENT_USER', 'DEFINER = ' + definer)

query_user = os.environ.get('SITE_QUERY_USER', '')
if not re.fullmatch(r'([A-Za-z_][A-Za-z0-9_]*)?', query_user):
    sys.exit('SITE_QUERY_USER is not a plain user name: ' + query_user)
sql = sql.replace('__USER_ARG__', '?user=' + query_user if query_user else '')


# To /query and never to a bare /: a server may redirect / to a page of its own (play.clickhouse.com
# does, whatever the method), and urllib follows that with a GET and gets a 200 - so every statement
# looked installed and none had run.
def request(body, timeout, **params):
    target = url + '/query' + ('?' + urllib.parse.urlencode(params) if params else '')
    req = urllib.request.Request(target, data=body, headers=headers)
    return urllib.request.urlopen(req, timeout=timeout).read().decode()


def post(query, body=b''):
    return request(body, 300, query=query)


# The static files, into a server-local table. ReplacingMergeTree keyed on the path, so a
# re-install supersedes rather than duplicates; every read is FINAL.
CONTENT_TYPES = {
    '.css': 'text/css; charset=UTF-8',
    '.js': 'application/javascript; charset=UTF-8',
    '.html': 'text/html; charset=UTF-8',
    '.svg': 'image/svg+xml',
    '.wasm': 'application/wasm',
    '.png': 'image/png',
    '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg',
    '.webp': 'image/webp', '.gif': 'image/gif',
    '.woff2': 'font/woff2',
    '.txt': 'text/plain; charset=UTF-8',
}
# Rebuilt rather than merged into: the files come from the repository every time, so a stale row
# for a file that has been renamed or removed has no reason to survive - and keeping the table
# append-only would leave a ReplacingMergeTree deciding between two rows whose `loaded_at` landed
# in the same second, which is a coin toss, not an update. The handlers are dropped and recreated
# by the statements below anyway, so the install already has a moment where the site is down.
post('CREATE DATABASE IF NOT EXISTS site')
post('DROP TABLE IF EXISTS site.assets SYNC')
post('CREATE TABLE site.assets ('
     'path String, content_type String, body String, loaded_at DateTime64(3) DEFAULT now64(3)) '
     'ENGINE = ReplacingMergeTree(loaded_at) ORDER BY path')

# The files to upload: the site's own static assets under their bare names, and every README's
# figures as `images/<dataset>/<file>`. The figures live beside the prose in the repository and
# are not published to R2 with the data, so the only way a reader sees them is from here.
files = []
static = os.path.join('site', 'static')
for name in sorted(os.listdir(static)):
    if os.path.isfile(os.path.join(static, name)):
        files.append((name, os.path.join(static, name)))
for images in sorted(glob.glob(os.path.join('*', 'images', '*'))):
    dataset = images.split(os.sep)[0]
    if not os.path.isfile(images) or not os.path.isdir(os.path.join(dataset, 'queries')):
        continue
    files.append(('images/%s/%s' % (dataset, os.path.basename(images)), images))

# RowBinary, so nothing in the file can be read as a delimiter: the templates are full of
# tabs, newlines and quotes, and play.js is 400 KB of them.
def varint(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        out.append(b | (0x80 if n else 0))
        if not n:
            return bytes(out)


def row_binary(*values):
    return b''.join(varint(len(v)) + v for v in values)


# The handlers name this table, so it has to exist before them; it is filled after them, from a
# view they are created with. One card per granule: a request reads its own and no other.
post('CREATE TABLE IF NOT EXISTS site.cards (name String, body String) '
     'ENGINE = MergeTree ORDER BY name SETTINGS index_granularity = 1')

loaded = 0
for name, path in files:
    ctype = CONTENT_TYPES.get(os.path.splitext(name)[1], 'application/octet-stream')
    with open(path, 'rb') as fh:
        body = fh.read()
    if name == 'app.js':
        body = body.replace(b'__QUERY_USER__', query_user.encode())
    post('INSERT INTO site.assets (path, content_type, body) FORMAT RowBinary',
         row_binary(name.encode(), ctype.encode(), body))
    loaded += 1
print('uploaded %d file(s) to site.assets on %s' % (loaded, url))

# Does this server's site_tables carry the recorded sizes yet? A published schema only changes
# with a full republish, so the handlers have to work either way.
def q(text):
    return request(text.encode(), 60).strip()
try:
    cols = q("SELECT groupArray(name) FROM system.columns WHERE database = 'datasets'"
             " AND table = 'site_tables'")
except Exception:
    cols = ''
has_sizes = "'rows'" in cols
has_uncompressed = "'bytes_uncompressed'" in cols
sql = sql.replace('__ST_ROWS__', 'st.rows' if has_sizes else '0')
sql = sql.replace('__ST_BYTES__', 'st.bytes' if has_sizes else '0')
sql = sql.replace('__ST_BYTES_U__', 'st.bytes_uncompressed' if has_uncompressed else '0')
print('recorded sizes: ' + ('available' if has_sizes else 'not on this server yet, showing live only')
      + '; uncompressed: ' + ('available' if has_uncompressed else 'not published yet, live only'))

# The writer's published record of when each table last received rows (and its size, an hour old
# at most). Probed the same way: a server attached before table_stats was published must still
# serve pages, just without the update times. Either way the result has the same columns.
try:
    has_stats = q("SELECT count() FROM system.tables WHERE database = 'datasets'"
                  " AND name = 'table_stats'") == '1'
except Exception:
    has_stats = False
sql = sql.replace('__STATS__',
    "(SELECT table, last_update, rows, bytes, bytes_uncompressed FROM datasets.table_stats"
    " WHERE time = (SELECT max(time) FROM datasets.table_stats))" if has_stats else
    "(SELECT '' AS table, toDateTime(0) AS last_update, toUInt64(0) AS rows,"
    " toUInt64(0) AS bytes, toUInt64(0) AS bytes_uncompressed LIMIT 0)")
print('update times: ' + ('from datasets.table_stats' if has_stats
                          else 'table_stats not attached here yet, not shown'))

# The star counts, copied daily out of the private Cloud service that collects them
# (lib/record-stars.sh). The same probe and the same fallback: without the table every dataset
# simply shows no stars.
try:
    has_stars = q("SELECT count() FROM system.tables WHERE database = 'datasets'"
                  " AND name = 'dataset_stars'") == '1'
except Exception:
    has_stars = False
sql = sql.replace('__STARS__',
    "(SELECT dataset, stars FROM datasets.dataset_stars"
    " WHERE time = (SELECT max(time) FROM datasets.dataset_stars))" if has_stars else
    "(SELECT '' AS dataset, toUInt64(0) AS stars LIMIT 0)")
print('stars: ' + ('from datasets.dataset_stars' if has_stars
                   else 'dataset_stars not attached here yet, not shown'))
# Split on semicolons that end a statement, keeping string literals intact.
stmts, cur, i, n = [], [], 0, len(sql)
while i < n:
    c = sql[i]
    if c in "'\"`":
        j = i + 1
        while j < n and sql[j] != c:
            j += 2 if sql[j] == '\\' else 1
        cur.append(sql[i:j+1]); i = j + 1; continue
    if c == '-' and sql[i:i+2] == '--':
        j = sql.find('\n', i); j = n if j < 0 else j
        cur.append(sql[i:j]); i = j; continue
    if c == ';':
        stmts.append(''.join(cur)); cur = []; i += 1; continue
    cur.append(c); i += 1
if ''.join(cur).strip(): stmts.append(''.join(cur))

ok = 0
for s in stmts:
    body = '\n'.join(l for l in s.split('\n') if not l.strip().startswith('--')).strip()
    if not body: continue
    try:
        request(s.encode(), 60)
        ok += 1
    except Exception as e:
        detail = e.read().decode()[:400] if hasattr(e, 'read') else str(e)
        print('FAILED: ' + body.split('\n')[0][:80] + '\n  ' + detail, file=sys.stderr)
        sys.exit(1)
print(f'installed {ok} handler statement(s) on {url}')

# The preview cards. Swapped in whole, so a link shared during an install still has its picture.
listed = [json.loads(l) for l in q('''
    SELECT name, title, tags,
           concat(formatReadableQuantity(rows), ' rows · ', formatReadableSize(bytes)) AS stats
    FROM site.listing ORDER BY name FORMAT JSONEachRow''').splitlines()]
total = q('''SELECT concat(toString(count()), ' datasets · ', formatReadableQuantity(sum(rows)),
                    ' rows · ', formatReadableSize(sum(bytes))) FROM site.listing FORMAT TSVRaw''')
rows = [row_binary(b'index', cards.card('datasets',
        'Public datasets for research and testing, attachable from any ClickHouse', total, []))]
for d in listed:
    rows.append(row_binary(d['name'].encode(), cards.card(
        d['name'], d['title'], d['stats'], d['tags'], cards.figure(d['name']))))
post('DROP TABLE IF EXISTS site.cards_new SYNC')
post('CREATE TABLE site.cards_new AS site.cards')
post('INSERT INTO site.cards_new FORMAT RowBinary', b''.join(rows))
post('EXCHANGE TABLES site.cards_new AND site.cards')
post('DROP TABLE site.cards_new SYNC')
print('drew %d preview card(s), %.1f MB' % (len(rows), sum(map(len, rows)) / 1e6))
PY
