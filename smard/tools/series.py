#!/usr/bin/env python3
"""Write series.tsv from SMARD's own catalog: every series except day-ahead prices.

  tools/series.py > series.tsv      regenerate, then review the diff
  tools/series.py --check           print the series and regions the committed file does not have

The names in series.tsv are the sort key of the tables, so they are committed rather than derived
on every run: a reworded translation upstream must not start a second copy of a series.
"""
import json
import os
import re
import sys
import urllib.request

APP = 'https://www.smard.de/app'
PRICES = 8          # "Day-ahead prices": see README, Licence
RENAME = {15004390: 'balancing_energy_net_income', 16004391: 'balancing_services',
          16000418: 'network_security', 16000419: 'countertrading'}
TABLE = {'quarterhour': 'smard', 'year': 'smard_capacity', 'month': 'smard_costs'}


def get(path):
    with urllib.request.urlopen(f'{APP}/{path}.json', timeout=60) as r:
        return json.load(r)


def slug(s):
    s = s.replace('(+)', ' positive').replace('(-)', ' negative')
    return re.sub(r'[^a-z0-9]+', '_', s.lower()).strip('_')


def catalog():
    names = get('assets/translations/lang-en')
    out, keys = [], set()
    for main in get('chart_configuration/market_data_configuration')['main']:
        for sub in main['sub']:
            if sub['id'] == PRICES:
                continue
            category = names[sub['name']]
            for group in sub['module'].values():
                for m in group if isinstance(group, list) else [group]:
                    if not m:
                        continue
                    name = names[m['name']]
                    flow = re.fullmatch(r'(.+) \((export|import)\)', name)
                    series = RENAME.get(m['id']) or (flow[2] if flow else slug(name))
                    partner = flow[1] if flow else ''
                    for r in m['region']:
                        key = (slug(category), r, series, partner)
                        if key in keys:
                            sys.exit(f'two series share the key {key}')
                        keys.add(key)
                    out.append((m['id'], TABLE[m['source_resolution']], slug(category), series, partner,
                                names[m['unit']], category, name, ','.join(sorted(m['region']))))
    return sorted(out)


rows = catalog()
if sys.argv[1:] == ['--check']:
    have = set()
    for line in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'series.tsv')):
        f = line.rstrip('\n').split('\t')
        have |= {(f[0], r) for r in f[8].split(',')}
    for row in rows:
        for r in row[8].split(','):
            if (str(row[0]), r) not in have:
                print(row[0], r, row[6], '/', row[7])
else:
    for row in rows:
        print(*row, sep='\t')
