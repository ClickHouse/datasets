"""Builds the uci_datasets rows: one JSON object per line, with exactly the table's columns.

    python3 -I catalog.py <cache dir> <out.jsonl>

For every dataset the repository lists: the API document (/api/dataset?id=<id>) and the licence
from the dataset's web page. Both are cached in <cache dir>, so an interrupted run resumes. One
request at a time - the repository is a university server, and the whole pass is ~1,400 requests.

Every listed dataset must arrive. A dataset whose document or licence cannot be had after retries
stops the run, rather than leaving a catalogue that is quietly short.
"""
import html, json, os, re, sys, time, urllib.request

BASE = os.environ.get('UCI_BASE', 'https://archive.ics.uci.edu')
cache, out_path = sys.argv[1], sys.argv[2]
os.makedirs(cache, exist_ok=True)


def get(url):
    for attempt in range(5):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={'User-Agent': 'datasets-loader'}), timeout=120) as r:
                return r.read()
        except Exception as e:
            err = e
            time.sleep(5 * (attempt + 1))
    raise SystemExit(f'{url}: {err}')


def cached(name, fetch):
    p = os.path.join(cache, name)
    if not os.path.exists(p):
        data = fetch()
        with open(p + '.part', 'wb') as f:
            f.write(data)
        os.replace(p + '.part', p)
    return open(p, 'rb').read()


def licence_section(page):
    # The page has a section headed License; donors' own descriptions, earlier on the page, also
    # talk about licences (dataset 250 says CC BY-SA there), so the search starts at the heading.
    # What is cached is the section's HTML, not the parse of it, so the parse can change without
    # asking the repository again.
    h = page.decode('utf-8', 'replace')
    i = h.find('>License</h1>')
    return h[i:i + 4000].encode() if i >= 0 else b''


def licence_of(sec):
    sec = sec.decode('utf-8', 'replace')
    # Everything after the heading up to the next part of the page, which is the cookie banner.
    text = html.unescape(re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', ' ', sec))).strip()
    text = re.sub(r'^>?License ', '', text)
    text = re.split(r' By using the UCI Machine Learning Repository| <path', text)[0].strip()
    # Most say 'This dataset is licensed under a Creative Commons Attribution 4.0 International
    # (CC BY 4.0) license. This allows ...', and the licence is the name in the middle. Datasets
    # the repository only links to say 'See linked dataset for licensing information.', and that
    # is recorded as it stands: it is what the repository says.
    m = re.search(r'licensed under (?:a |an |the )?(.+?) license\.', text)
    href = re.search(r'href="(https?://creativecommons\.org/[^"]+)"', sec)
    return {'licence': (m.group(1) if m else text[:300]).strip(), 'licence_url': href.group(1) if href else ''}


def s(v):
    return '' if v is None else str(v)


def arr(v):
    if v is None:
        return []
    return [s(x) for x in (v if isinstance(v, list) else [v])]


listing = json.loads(get(f'{BASE}/api/datasets/list'))
ids = sorted(d['id'] for d in listing['data'])
if len(ids) < 600:
    raise SystemExit(f'the repository lists only {len(ids)} datasets')

with open(out_path + '.part', 'w') as out:
    for n, i in enumerate(ids):
        raw = cached(f'{i}.json', lambda: get(f'{BASE}/api/dataset?id={i}'))
        doc = json.loads(raw)
        if doc.get('status') != 200:
            raise SystemExit(f'dataset {i}: the API answered {doc.get("status")} {doc.get("message")}')
        x = doc['data']
        lic = licence_of(cached(f'{i}.licence.html', lambda: licence_section(get(x['repository_url']))))
        if not lic['licence']:
            raise SystemExit(f'dataset {i}: no licence section on {x["repository_url"]}')
        ai = x.get('additional_info') or {}
        ip = x.get('intro_paper') or {}
        lu = None
        if x.get('last_updated'):
            lu = time.strftime('%Y-%m-%d', time.strptime(x['last_updated'], '%a %b %d %Y'))
        row = {
            'id': x['uci_id'], 'name': s(x['name']), 'repository_url': s(x['repository_url']),
            'data_url': s(x.get('data_url')), 'abstract': s(x.get('abstract')).strip(), 'area': s(x.get('area')),
            'tasks': arr(x.get('tasks')), 'characteristics': arr(x.get('characteristics')),
            'feature_types': arr(x.get('feature_types')), 'num_instances': x.get('num_instances') or 0,
            'num_features': x.get('num_features'), 'demographics': arr(x.get('demographics')),
            'target_columns': arr(x.get('target_col')), 'index_columns': arr(x.get('index_col')),
            'has_missing_values': s(x.get('has_missing_values')), 'missing_values_symbol': s(x.get('missing_values_symbol')),
            'year_created': x.get('year_of_dataset_creation'), 'last_updated': lu, 'doi': s(x.get('dataset_doi')),
            'creators': arr(x.get('creators')),
            'intro_paper': {'title': s(ip.get('title')), 'authors': s(ip.get('authors')), 'venue': s(ip.get('venue')),
                            'year': ip.get('year'), 'doi': s(ip.get('DOI')), 'url': s(ip.get('URL'))},
            'variables': [{'name': s(v.get('name')), 'role': s(v.get('role')), 'type': s(v.get('type')),
                           'demographic': s(v.get('demographic')), 'description': s(v.get('description')),
                           'units': s(v.get('units')), 'missing_values': s(v.get('missing_values'))}
                          for v in x.get('variables') or []],
            'external_url': s(x.get('external_url')),
            'licence': lic['licence'], 'licence_url': lic['licence_url'],
            'api_json': raw.decode('utf-8'),
        }
        for k in ('summary', 'purpose', 'funded_by', 'instances_represent', 'recommended_data_splits',
                  'sensitive_data', 'preprocessing_description', 'variable_info', 'citation'):
            row[k] = s(ai.get(k))
        out.write(json.dumps(row, ensure_ascii=False) + '\n')
        if n % 100 == 99:
            print(f'{n + 1} of {len(ids)}', file=sys.stderr, flush=True)
os.replace(out_path + '.part', out_path)
print(len(ids))
