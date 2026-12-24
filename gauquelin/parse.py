"""Turns the Open Gauquelin Database pg_dump into one JSONEachRow file per table.

    python3 -I parse.py <ogdb-pg-dump> <output dir>

Reads the COPY blocks of the `public` schema and flattens their JSON. Anything it does not
expect - an unknown key in a person's birth or name, a missing block, a dangling id - stops it,
so a changed dump fails here instead of losing data silently.
"""
import collections
import datetime
import json
import os
import re
import sys

ESC = {'n': '\n', 't': '\t', 'r': '\r', 'b': '\b', 'f': '\f', 'v': '\v', '\\': '\\'}
WANTED = ('person', 'person_groop', 'groop', 'issue', 'source', 'wikiproject', 'wikiproject_issue')
STAMP = re.compile(r'^(\d{4})-(\d\d)-(\d\d)(?: +(.*?))? *$')
CLOCK = re.compile(r'^\.?(\d\d)[:,](\d\d)(?::(\d\d))?\.?$')
OFFSET = re.compile(r'^([+-])(\d\d):(\d\d)(?::(\d\d))?$')


def field(s):
    return None if s == '\\N' else re.sub(r'\\(.)', lambda m: ESC.get(m[1], m[1]), s)


def read_dump(path):
    tables, cols, rows = {}, None, None
    with open(path, encoding='utf8', newline='\n') as f:
        for line in f:
            line = line.rstrip('\n')
            if rows is not None:
                if line == '\\.':
                    rows = None
                else:
                    rows.append(dict(zip(cols, map(field, line.split('\t')), strict=True)))
            else:
                m = re.match(r'^COPY public\.(\w+) \((.*)\) FROM stdin;$', line)
                if m and m[1] in WANTED:
                    cols, rows = m[2].split(', '), []
                    tables[m[1]] = rows
    if rows is not None:
        sys.exit('the last COPY block never ended')
    missing = set(WANTED) - set(tables)
    if missing:
        sys.exit(f'no COPY block for {sorted(missing)}')
    return tables


def known(d, keys, what):
    extra = set(d) - set(keys.split())
    if extra:
        sys.exit(f'unknown keys in {what}: {sorted(extra)}')


def stamp(s):
    """-> (date, seconds since that midnight or None). The clock may read 24:00.

    A date no calendar has (the source holds typing errors such as 1893-12-47) gives (None, None);
    the text itself is kept in birth_local / birth_ut."""
    m = STAMP.match(s or '')
    try:
        day = datetime.date(int(m[1]), int(m[2]), int(m[3]))
    except (TypeError, ValueError):
        return None, None
    c = CLOCK.match(m[4] or '')
    return day, (int(c[1]) * 3600 + int(c[2]) * 60 + int(c[3] or 0)) if c else None


def julian_day(day, seconds):
    # date.toordinal() is proleptic Gregorian; day 1 begins at JD 1721425.5.
    return round(day.toordinal() + 1721424.5 + seconds / 86400, 6)


def place(p):
    known(p, 'c1 c2 c3 cy lg lat name geoid', 'a place')
    # The source writes 0, 0 where it has no coordinates.
    has = p['lg'] is not None and p['lat'] is not None and (p['lg'], p['lat']) != (0, 0)
    return has, int(p['geoid'] or 0) or None


def person(r, groups):
    n, b, d = (json.loads(r[k]) for k in ('name', 'birth', 'death'))
    known(n, 'fame nobl nobility alter given family spouse official', 'a name')
    known(b, 'lmt tzo date note place notime date-ut', 'a birth')
    known(d, 'tz lmt date note place date-ut', 'a death')
    acts = json.loads(r['acts']) or {}
    known(acts, 'birth', 'acts')
    local_day, local_s = stamp(b['date'])
    ut_day, ut_s = stamp(b['date-ut'])
    jd = None
    if ut_s is not None:
        jd = julian_day(ut_day, ut_s)
    elif local_s is not None and (o := OFFSET.match(b['tzo'] or '')):
        off = int(o[2]) * 3600 + int(o[3]) * 60 + int(o[4] or 0)
        jd = julian_day(local_day, local_s - (off if o[1] == '+' else -off))
    has, geoid = place(b['place'])
    day = local_day or ut_day
    death_day, _ = stamp(d['date'])
    return {
        'id': int(r['id']), 'slug': r['slug'],
        'family_name': n['family'], 'given_name': n['given'],
        'nobiliary_particle': n['nobl'] or n.get('nobility') or '',
        'official_family_name': n['official']['family'] or '',
        'official_given_name': n['official']['given'] or '',
        'known_as': ' '.join(filter(None, (n['fame']['full'], n['fame']['given'], n['fame']['family']))),
        'other_names': [str(x) for x in n['alter'] if x], 'spouse_names': [str(x) for x in n['spouse'] if x],
        'sex': r['sex'] or '',
        'occupations': json.loads(r['occus']), 'groups': groups,
        'birth_date': day and day.isoformat(),
        'birth_time_known': local_s is not None or ut_s is not None,
        'birth_julian_day': jd,
        'birth_local': b['date'] or '', 'birth_ut': b['date-ut'] or '', 'birth_utc_offset': b['tzo'] or '',
        'birth_place': b['place']['name'] or '', 'birth_country': b['place']['cy'] or '',
        'birth_admin2': b['place']['c2'] or '', 'birth_admin3': b['place']['c3'] or '',
        'birth_longitude': b['place']['lg'] if has else None,
        'birth_latitude': b['place']['lat'] if has else None,
        'birth_geonames_id': geoid, 'birth_note': b['note'] or '',
        'death_date': death_day and death_day.isoformat(),
        'death_place': d['place']['name'] or '', 'death_country': d['place']['cy'] or '',
        'trust': r['trust'] and int(r['trust']),
        'ids_in_sources': json.loads(r['ids_in_sources']), 'partial_ids': json.loads(r['partial_ids']),
        'notes': [x for x in json.loads(r['notes']) if x],
        'birth_certificate': json.dumps(acts['birth'], ensure_ascii=False) if acts else '',
    }


def main(dump, out):
    t = read_dump(dump)
    os.makedirs(out, exist_ok=True)

    def write(name, rows):
        with open(os.path.join(out, name + '.jsonl'), 'w', encoding='utf8') as f:
            for r in rows:
                f.write(json.dumps(r, ensure_ascii=False) + '\n')
        print(f'{name}\t{len(rows)}')

    js = lambda s: json.loads(s) if s else None
    slug_of = {p['id']: p['slug'] for p in t['person']}
    group = {g['id']: g for g in t['groop']}
    member = collections.defaultdict(list)
    for m in t['person_groop']:
        # Occupation groups follow from `occupations`; the ones kept are the published samples.
        if group[m['id_groop']]['type'] == 'history':
            member[m['id_person']].append(group[m['id_groop']]['slug'])

    write('persons', [person(p, sorted(member[p['id']])) for p in t['person']])
    write('records', [{
        'source': h['source'], 'person_id': int(p['id']), 'person_slug': p['slug'], 'seq': i,
        'imported_at': int(datetime.datetime.fromisoformat(h['date']).timestamp()), 'command': h['command'],
        'raw': {k: '' if v is None else str(v) for k, v in h['raw'].items()},
        'changes': json.dumps(h['new'], ensure_ascii=False),
    } for p in t['person'] for i, h in enumerate(json.loads(p['history']), 1)])
    write('groups', [{
        'slug': g['slug'], 'name': g['name'], 'type': {'occu': 'occupation'}.get(g['type'], g['type']),
        'persons': int(g['n']), 'wikidata_id': g['wd'], 'description': g['description'],
        'sources': js(g['sources']) or [], 'parents': js(g['parents']) or [], 'children': js(g['children']) or [],
    } for g in t['groop']])
    project = {w['id']: w['slug'] for w in t['wikiproject']}
    todo = collections.defaultdict(list)
    for w in t['wikiproject_issue']:
        todo[w['id_issue']].append(project[w['id_project']])
    write('issues', [{
        'id': int(i['id']), 'person_id': int(i['id_person']), 'person_slug': slug_of[i['id_person']],
        'type': i['type'], 'description': i['description'] or '', 'projects': todo[i['id']],
    } for i in t['issue']])
    write('sources', [{
        'slug': s['slug'], 'name': s['name'], 'type': s['type'], 'authors': js(s['authors']) or [],
        'description': s['description'] or '', 'parents': js(s['parents']) or [],
    } for s in t['source']])


main(*sys.argv[1:])
