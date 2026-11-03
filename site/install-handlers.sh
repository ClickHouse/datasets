#!/usr/bin/env bash
# Installs the website's HTTP handlers on a ClickHouse server.
#
#   site/install-handlers.sh                 the reader on $SITE_URL (default localhost:8223)
#   SITE_URL=http://host:8123 site/install-handlers.sh
#
# Handlers are server-local objects rather than data, so they are not published with the
# datasets; whichever server is to serve the site runs this once. The site reads the
# datasets.site_* tables, so that server has to have the published database attached.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
SITE_URL="${SITE_URL:-http://localhost:8223}"

# One statement at a time: the HTTP interface takes a single query per request.
python3 - "$SITE_URL" <<'PY'
import sys, urllib.request, re
url = sys.argv[1]
sql = open('site/handlers/site.sql').read()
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
        urllib.request.urlopen(urllib.request.Request(url + '/', data=s.encode()), timeout=60).read()
        ok += 1
    except Exception as e:
        detail = e.read().decode()[:400] if hasattr(e, 'read') else str(e)
        print('FAILED: ' + body.split('\n')[0][:80] + '\n  ' + detail, file=sys.stderr)
        sys.exit(1)
print(f'installed {ok} handler statement(s) on {url}')
PY
