#!/usr/bin/env python3
"""Download one region and period from SMARD's bulk download, every category of one table.

  fetch.py <table> <region> <from> <to> <rows.tsv> <ledger.tsv>

<from> and <to> are dates, midnight German time, `to` exclusive. rows.tsv gets one line per
measurement (region, scope, category, series, partner, time, value) and ledger.tsv one line per
category (table, region, category, from, to, values). Exits non-zero, having written neither, if
any category could not be read completely.
"""
import csv
import datetime as dt
import io
import json
import os
import sys
import time
import urllib.error
import urllib.request
from zoneinfo import ZoneInfo

URL = 'https://www.smard.de/nip-download-manager/nip/download/market-data'
TZ = ZoneInfo('Europe/Berlin')
RESOLUTION = {'smard': 'quarterhour', 'smard_capacity': 'year', 'smard_costs': 'month'}
SCOPE = {'DE': 'country', 'AT': 'country', 'LU': 'country',
         'DE-LU': 'bidding_zone', 'DE-AT-LU': 'bidding_zone',
         '50Hertz': 'control_area', 'Amprion': 'control_area', 'TenneT': 'control_area',
         'TransnetBW': 'control_area', 'APG': 'control_area', 'Creos': 'control_area'}
PAUSE = float(os.environ.get('SMARD_PAUSE', '0.5'))


def epoch(day):
    return int(dt.datetime.combine(day, dt.time(), TZ).timestamp())


def post(region, start, end, resolution, ids):
    body = json.dumps({'request_form': [{
        'format': 'CSV', 'moduleIds': ids, 'region': region, 'type': 'discrete', 'language': 'en',
        'timestamp_from': start * 1000, 'timestamp_to': end * 1000, 'resolution': resolution}]})
    error = None
    for attempt in range(5):
        if attempt:
            time.sleep(15 * attempt)
        try:
            request = urllib.request.Request(URL, body.encode(), {'Content-Type': 'application/json'})
            with urllib.request.urlopen(request, timeout=120) as r:
                text = r.read().decode('utf-8-sig')
            time.sleep(PAUSE)
            # A request the server gives up on comes back as an HTML page with status 200.
            if text.startswith('Start date;') or 'No data for submitted query' in text[:300]:
                return text
            error = 'not a CSV: ' + repr(text[:80])
        except (OSError, UnicodeDecodeError) as e:
            error = e
    sys.exit(f'{region} {ids[0]}…: {error}')


def label(d, with_time):
    s = f'{d:%b} {d.day}, {d.year}'
    return s + f' {d.hour % 12 or 12}:{d:%M} {"AM" if d.hour < 12 else "PM"}' if with_time else s


def starts(first, last, resolution):
    """The start of every interval: (text the CSV must show, value to store)."""
    if resolution == 'quarterhour':
        # Counted in UTC. The CSV prints local time without an offset, so the hour that repeats
        # in October is told apart only by the order of the rows.
        for t in range(epoch(first), epoch(last), 900):
            yield label(dt.datetime.fromtimestamp(t, TZ), True), t
        return
    d = first
    while d < last:
        yield label(d, False), d.isoformat()
        if resolution == 'year':
            d = d.replace(year=d.year + 1)
        else:
            d = (d.replace(day=28) + dt.timedelta(days=4)).replace(day=1)


def convert(text, series, expected, name):
    """Yield (series, time, value), checking the header and the timestamp of every row."""
    rows = csv.reader(io.StringIO(text), delimiter=';')
    header = next(rows)
    # The columns come in the catalog's order, not the order asked for, so they are found by name.
    by_title = {f'{s["title"]} [{s["unit"]}] Original resolutions': s for s in series}
    columns = [by_title.pop(h, None) for h in header[2:]]
    if None in columns or by_title:
        sys.exit(f'{name}: unexpected columns {header[2:]}, missing {list(by_title)}')
    n = 0
    for row in rows:
        if not row:
            continue
        # A period outside a series' life: the header, then this instead of rows.
        if n == 0 and row[0].startswith('No data'):
            return
        if n >= len(expected) or row[0] != expected[n][0]:
            sys.exit(f'{name}: row {n} is {row[0]!r}, expected {expected[n:n + 1]}')
        for s, v in zip(columns, row[2:], strict=True):
            if v != '-':
                yield s, expected[n][1], float(v.replace(',', ''))
        n += 1
    if n != len(expected):
        sys.exit(f'{name}: {n} rows, expected {len(expected)}')


def main():
    table, region, first, last, rows_path, ledger_path = sys.argv[1:]
    first, last = dt.date.fromisoformat(first), dt.date.fromisoformat(last)
    resolution = RESOLUTION[table]
    categories = {}
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'series.tsv')) as f:
        for line in f:
            i, t, category, series, partner, unit, _, title, regions = line.rstrip('\n').split('\t')
            if t == table and region in regions.split(','):
                categories.setdefault(category, []).append(
                    {'id': int(i), 'series': series, 'partner': partner, 'unit': unit, 'title': title})
    expected = list(starts(first, last, resolution))
    out, ledger = [], []
    for category, series in categories.items():
        text = post(region, epoch(first), epoch(last), resolution, [s['id'] for s in series])
        n = 0
        for s, t, v in convert(text, series, expected, f'{region}/{category}/{first}'):
            out.append(f'{region}\t{SCOPE[region]}\t{category}\t{s["series"]}\t{s["partner"]}\t{t}\t{v}\n')
            n += 1
        ledger.append(f'{table}\t{region}\t{category}\t{first}\t{last}\t{n}\n')
    for path, lines in (rows_path, out), (ledger_path, ledger):
        with open(path, 'w') as f:
            f.writelines(lines)


main()
