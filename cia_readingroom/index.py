#!/usr/bin/env python3
"""The CIA reading room index, from the Internet Archive's bulk search API to TSV.

    index.py > documents.tsv

The bulk search API is the fast route: 10,000 items a request with a cursor, so the whole
1,003,512-item collection is about a hundred requests rather than a million. Anything else
that walks archive.org item by item is doing it wrong.

The title arrives as "CIA Reading Room 0000007171: REMARKS BY WILLIAM WEBSTER..." - the
document number repeated, then the real title - and is split back apart here.
"""
import json, re, sys, time, urllib.parse, urllib.request

API = 'https://archive.org/services/search/v1/scrape'
UA = 'ClickHouse public datasets (datasets@clickhouse.com)'
FIELDS = 'identifier,title,date,publicdate,item_size'
TITLE = re.compile(r'^CIA Reading Room ([0-9A-Za-z\-]+):\s*(.*)$', re.S)


def esc(s):
    return (str(s or '').replace('\\', '\\\\').replace('\t', '\\t')
                        .replace('\n', '\\n').replace('\r', '\\r'))


def get(url, tries=6):
    for attempt in range(tries):
        try:
            req = urllib.request.Request(url, headers={'User-Agent': UA})
            with urllib.request.urlopen(req, timeout=120) as r:
                return json.load(r)
        except Exception as e:
            if attempt == tries - 1:
                raise
            time.sleep(5 * (attempt + 1))


def main():
    cursor, n = None, 0
    while True:
        q = {'q': 'collection:ciareadingroom', 'count': '10000', 'fields': FIELDS}
        if cursor:
            q['cursor'] = cursor
        d = get(API + '?' + urllib.parse.urlencode(q))
        items = d.get('items') or []
        for it in items:
            ident = it.get('identifier') or ''
            title = it.get('title') or ''
            m = TITLE.match(title)
            doc_id, real_title = (m.group(1), m.group(2)) if m else (
                ident.replace('cia-readingroom-document-', ''), title)
            # Both dates are ISO with a Z; the document date is often absent.
            d1 = (it.get('date') or '')[:10]
            d2 = (it.get('publicdate') or '')[:19].replace('T', ' ')
            sys.stdout.write('\t'.join([
                esc(doc_id), esc(ident), esc(real_title.strip()),
                d1 if re.match(r'^\d{4}-\d{2}-\d{2}$', d1) else '1900-01-01',
                d2 if re.match(r'^\d{4}-\d{2}-\d{2} ', d2) else '1970-01-01 00:00:00',
                str(it.get('item_size') or 0),
            ]) + '\n')
            n += 1
        cursor = d.get('cursor')
        print('%d items' % n, file=sys.stderr)
        if not cursor or not items:
            break
    print('total=%d' % n, file=sys.stderr)


if __name__ == '__main__':
    main()
