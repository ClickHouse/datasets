"""Lists the recordings of media.ccc.de and video.fosdem.org. usage: fetch.py <dir>

Writes <dir>/jobs.jsonl, what gpu/worker.py has to transcribe, and <dir>/talks.jsonl, the metadata of
the same talks. What is fetched is kept in <dir>: an event of media.ccc.de is fetched again only when
its updated_at moved, and FOSDEM's listing and newest schedule every time."""
import collections, concurrent.futures as cf, glob, html, json, os, random, re, sys, time
import urllib.parse, urllib.request
import xml.etree.ElementTree as ET

UA = {'User-Agent': 'ClickHouse public datasets'}
API = 'https://api.media.ccc.de/public/conferences'
FOSDEM = 'https://video.fosdem.org/'
VIDEO = r'\.(webm|mp4|avi|ogg|ogv|mov|mp3)$'
UNIT = {'B': 1, 'KiB': 2**10, 'MiB': 2**20, 'GiB': 2**30}


def get(url, tries=5):
    for i in range(tries):
        try:
            return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60).read()
        except Exception as e:
            if i == tries - 1 or getattr(e, 'code', 0) == 404:
                raise
            time.sleep(3 * (i + 1))


def save(path, body):
    with open(path + '.tmp', 'wb') as f:
        f.write(body)
    os.rename(path + '.tmp', path)


def fetch_ccc(d):
    # Conference by conference: the pages of /public/events overlap and miss a third of the events.
    os.makedirs(f'{d}/events', exist_ok=True)
    confs = json.loads(get(API))['conferences']
    events = {}
    with cf.ThreadPoolExecutor(8) as ex:
        for c in ex.map(lambda c: json.loads(get(c['url'])), confs):
            for e in c['events']:
                events[e['guid']] = e

        def one(e):
            p = f"{d}/events/{e['guid']}.json"
            if os.path.exists(p) and json.load(open(p))['updated_at'][:10] >= e['updated_at'][:10]:
                return
            body = get(e['url'])
            json.loads(body)
            save(p, body)
        list(ex.map(one, [e for e in events.values() if NEW_ONLY is False or not os.path.exists(f"{d}/events/{e['guid']}.json")]))
    assert len(events) > 17000, len(events)
    return events


def fetch_fosdem(d):
    os.makedirs(f'{d}/schedule', exist_ok=True)
    files, todo, seen = {}, [''], {''}
    with cf.ThreadPoolExecutor(8) as ex:
        while todo:
            more = []
            for p, body in zip(todo, ex.map(lambda p: get(FOSDEM + p).decode('utf8', 'replace'), todo)):
                for row in re.findall(r'<tr.*?</tr>', body, re.S):
                    m = re.search(r'href="([^"?]+)"', row)
                    u = m and urllib.parse.urljoin('/' + p, html.unescape(m[1]))
                    if not u or not u.startswith('/' + p) or u == '/' + p:
                        continue
                    u = u[1:]
                    if u.endswith('/'):
                        if u not in seen and not u.startswith('2014/previews'):
                            seen.add(u)
                            more.append(u)
                    else:
                        s = re.search(r'([\d.]+)\s*(B|[KMG]iB)\b', re.sub('<[^>]*>', ' ', row))
                        files[u] = float(s[1]) * UNIT[s[2]] if s else 0
            todo = more
    years = sorted({p[:4] for p in files if p[:4].isdigit() and p[:4] >= '2012'})
    for y in years:
        p = f'{d}/schedule/{y}.xml'
        if not os.path.exists(p) or y == years[-1]:
            for u in (f'https://archive.fosdem.org/{y}/schedule/xml', f'https://fosdem.org/{y}/schedule/xml'):
                try:
                    body = get(u, 2)
                    ET.fromstring(body)
                    save(p, body)
                    break
                except Exception as e:
                    print(y, u, repr(e), file=sys.stderr)
    assert len(files) > 15000, len(files)
    return files


def ccc(events, d):
    order = ['webm-hd', 'av1-hd', 'h264-hd', 'webm-sd', 'h264-sd']
    for g in sorted(events):
        e = json.load(open(f'{d}/events/{g}.json'))
        lang, r = e['original_language'] or '', e['recordings']
        native = lambda x: (x['language'] or '').split('-')[0] == lang
        folder = lambda x: x['folder'].split('/')[-1]
        video = [x for x in r if x['mime_type'].startswith('video')]
        # Some talks have a second video of the slides alone. Those are read, and the talk is listened to.
        only = sorted((x for x in video if folder(x).startswith('slides-')), key=lambda x: -(x['size'] or 0))
        video = sorted((x for x in video if x not in only), key=lambda x: (
            not native(x), order.index(folder(x)) if folder(x) in order else 9, -(x['size'] or 0)))
        audio = sorted((x for x in r if x['mime_type'].startswith('audio') and native(x) and 'transl' not in x['folder']),
                       key=lambda x: 'opus' not in x['mime_type'])
        if not video and not audio:
            continue
        job = dict(id='ccc-' + g, language=lang, subtitles=[
            dict(url=x['recording_url'], language=x['language'], format=x['mime_type'], state=x.get('state') or '')
            for x in r if x['mime_type'] in ('application/x-subrip', 'text/vtt')])
        if video or only:
            job['video'] = (only or video)[0]['recording_url']
        job['other_videos'] = [x['recording_url'] for x in (only + video)[1:4]]
        if only and (audio or video) or not video:
            job['audio'] = (audio or video)[0]['recording_url']
        yield job, dict(talk_id='ccc/' + g, source='ccc', conference=e['conference_title'], title=e['title'] or '',
                        subtitle=e['subtitle'] or '', speakers=e['persons'] or [], date=(e['date'] or e['release_date'] or '1970-01-01')[:10],
                        track='', tags=[t for t in e['tags'] or [] if t], description=e['description'] or '', url=e['frontend_link'],
                        video_url=job.get('video') or job['audio'], stated_language=lang, views=e['view_count'] or 0)


def fosdem(files, d):
    stem = lambda p: re.sub(r'([-_](audio_only|video_small|video_full)|\.(xvid|vp8|vp9|av1|h264|theora))+$', '',
                            re.sub(VIDEO, '', p, flags=re.I), flags=re.I)
    # 2014's .ogv files are previews, not the talks.
    size = {p: s for p, s in files.items() if re.search(VIDEO, p, re.I) and not (p.startswith('2014/') and p.endswith('.ogv'))}
    plain = {urllib.parse.unquote(p): p for p in size}
    event = {}
    for f in sorted(glob.glob(f'{d}/schedule/*.xml')):
        year = f[-8:-4]
        for day in ET.parse(f).getroot().iter('day'):
            for e in day.iter('event'):
                text = lambda k: (e.findtext(k) or '').strip()
                url = text('url') or (f"https://archive.fosdem.org/{year}/schedule/event/{text('slug')}/" if text('slug') else '')
                m = dict(title=text('title'), subtitle=text('subtitle'), track=text('track'), date=day.get('date') or '', url=url,
                         speakers=[(p.text or '').strip() for p in e.iter('person')],
                         description='\n'.join(x for x in (text('abstract'), text('description')) if x))
                for a in [*e.iter('link'), *e.iter('attachment')]:
                    p = re.sub(r'^https?://(video|ftp|mirror)[^/]*/(pub/fosdem/|fosdem/)?', '', a.get('href') or '')
                    p = plain.get(urllib.parse.unquote(p))
                    if p:
                        event[p] = m
    rank = lambda p: (bool(re.search(r'\.mp3$|audio_only', p)), 'small' in p, '.av1.' not in p, -size[p], p)
    group = collections.defaultdict(list)
    for p in size:
        group[stem(p)].append(p)
    # 2018 and 2020 list hundreds of recordings twice, under two spellings of the room, and 2013 has hq/ and lq/
    # of one developer room. The copy that the schedule links to stays, or the bigger one.
    twins = collections.defaultdict(list)
    for k, v in group.items():
        p = min(v, key=rank)
        twins[k[:4], k.split('/')[-1].lower(), 0 if re.search('/[hl]q/', p) else size[p]].append((not any(x in event for x in v), -size[p], k))
    drop = {k for v in twins.values() for _, _, k in sorted(v)[1:]}
    for k, v in sorted(group.items()):
        v.sort(key=rank)
        if k in drop or size[v[0]] < 100_000:
            continue
        name, year = urllib.parse.unquote(k), k[:4]
        m = next((event[p] for p in v if p in event), None) or dict(
            title=name.split('/')[-1], subtitle='', track='', date='', url=FOSDEM + v[0], speakers=[], description='')
        i = ('fosdem-' + name.replace('/', '~')).encode()
        i = (i if len(i) < 200 else i[:180]).decode('utf8', 'ignore')
        job = dict(id=i, language='eng', video=FOSDEM + v[0], other_videos=[FOSDEM + p for p in v[1:4]], subtitles=[
            dict(url=FOSDEM + k + '.vtt', language='eng', format='text/vtt', state='')] if k + '.vtt' in files else [])
        conf = f'FOSDEM {year}' if year.isdigit() else k.split('/')[0]
        yield job, m | dict(talk_id='fosdem/' + name, source='fosdem', conference=conf, tags=[], views=0, stated_language='eng',
                            date=m['date'] or (f'{year}-02-01' if year.isdigit() else '1970-01-01'), video_url=job['video'])


if __name__ == '__main__':
    d, NEW_ONLY = sys.argv[1], os.environ.get('NEW_ONLY') == '1'
    if os.environ.get('OFFLINE') == '1':           # rebuild the lists from what is there
        events = [f[:-5] for f in os.listdir(f'{d}/events')]
        files = json.load(open(f'{d}/files.json'))
    else:
        events, files = fetch_ccc(d), fetch_fosdem(d)
        save(f'{d}/files.json', json.dumps(files).encode())
    pairs = [*ccc(events, d), *fosdem(files, d)]
    assert len({j['id'] for j, _ in pairs}) == len({t['talk_id'] for _, t in pairs}) == len(pairs)
    random.Random(1).shuffle(pairs)                # neither site gets the whole load, and the ETA is honest
    save(f'{d}/jobs.jsonl', ''.join(json.dumps(j) + '\n' for j, _ in pairs).encode())
    save(f'{d}/talks.jsonl', ''.join(json.dumps(t | dict(job=j['id']), ensure_ascii=False) + '\n' for j, t in pairs).encode())
    print(collections.Counter(t['source'] for _, t in pairs), 'with a scheduled event:', sum(t['source'] == 'fosdem' and t['track'] != '' for _, t in pairs))
