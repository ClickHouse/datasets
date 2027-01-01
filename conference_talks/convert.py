"""Turns the worker's results into rows. usage: convert.py <talks.jsonl> <dir of *.json.gz> <output dir>

Writes talks, speech, slides and subtitles, each as .jsonl. Only talks that have a result get a row."""
import gzip, html, json, os, re, sys

KINDS = ['BY-NC-ND', 'BY-NC-SA', 'BY-NC', 'BY-ND', 'BY-SA', 'BY']


def cc(text):
    """The Creative Commons license a text names, as 'CC BY-SA 4.0', or ''."""
    t = text.upper()
    if re.search(r'PUBLICDOMAIN/ZERO|\bCC[- ]?0\b', t):
        return 'CC0'
    words = dict(ATTRIBUTION='BY', NONCOMMERCIAL='NC', SHAREALIKE='SA', NODERIV='ND', NODERIVS='ND', NODERIVATIVES='ND')
    spelled = re.search(r'CREATIVE COMMONS[ :,-]*(ATTRIBUTION[A-Z -]*)', t)
    m = re.search(r'LICENSES/(BY(?:-(?:NC|ND|SA))*)(?:/(\d\.\d))?', t) or re.search(r'\bCC[- ]?(BY(?:[- ](?:NC|ND|SA))*)\b[ -]*(?:V?(\d\.\d))?', t)
    if m:
        kind, version = m[1].replace(' ', '-'), m[2]
    elif spelled:
        kind = '-'.join(words[w] for w in re.findall(r'[A-Z]+', spelled[1].replace('NON-COMMERCIAL', 'NONCOMMERCIAL').replace('SHARE-ALIKE', 'SHAREALIKE').replace('SHARE ALIKE', 'SHAREALIKE')) if w in words)
        version = (re.search(r'(\d\.\d)', t[spelled.start():spelled.end() + 20]) or [None, None])[1]
    else:
        return ''
    parts = set(kind.split('-'))
    kind = '-'.join(p for p in ('BY', 'NC', 'ND', 'SA') if p in parts)
    return f'CC {kind} {version}' if version else f'CC {kind}'


def license_of(talk, r):
    tags = r['media']['tags']
    for k, v in tags.items():
        if k.lower() in ('copyright', 'license', 'comment', 'description', 'wcop') and cc(v):
            return cc(v), 'file'
    if talk['source'] == 'fosdem':                 # what the site of each year says; nothing before 2012 is known
        y = talk['conference'][-4:]
        if y == '2006':
            return 'CC BY-NC-SA', 'site'
        if y.isdigit() and y >= '2012':
            return ('CC BY-SA 2.0 BE' if y <= '2013' else 'CC BY 2.0 BE' if y <= SITE_BY2 else 'CC BY 4.0'), 'site'
    for s in reversed(((r.get('screen') or {}).get('slides') or [])[-3:]):
        found = cc(' '.join(s['lines']))
        if found:
            return found, 'screen'
    return '', ''


SITE_BY2 = '2025'                               # 2026 is the first year under 4.0


def cues(body):
    """SRT and WebVTT alike: (start, end, text)."""
    sec = lambda t: sum(float(x) * 60 ** i for i, x in enumerate(reversed(t.replace(',', '.').split(':'))))
    time = r'((?:\d+:)?\d+:\d+[.,]\d+)'
    for block in re.split(r'\n\s*\n', body.replace('\r\n', '\n').replace('\r', '\n').lstrip('\ufeff')):
        m = re.search(time + r'\s*-->\s*' + time + r'[^\n]*\n(.*)', block, re.S)
        if m:
            text = html.unescape(re.sub(r'<[^>]+>|\{\\[^}]*\}', '', m[3])).strip()
            if text:
                yield round(sec(m[1]), 3), round(sec(m[2]), 3), text


def main():
    talks, src, out = [json.loads(l) for l in open(sys.argv[1], encoding='utf8')], sys.argv[2], sys.argv[3]
    f = {k: open(f'{out}/{k}.jsonl', 'w', encoding='utf8') for k in ('talks', 'speech', 'slides', 'subtitles')}
    put = lambda k, row: f[k].write(json.dumps(row, ensure_ascii=False) + '\n')
    n = 0
    for t in talks:
        p = f"{src}/{t.pop('job')}.json.gz"
        if not os.path.exists(p):
            continue
        r = json.load(gzip.open(p, 'rt', encoding='utf8'))
        n += 1
        speech, screen = r.get('speech') or {}, r.get('screen') or {}
        lic, where = license_of(t, r)
        withheld = '-ND' in lic
        said = [] if withheld else [s for s in speech.get('sentences', [])]
        seen = [] if withheld else screen.get('slides', [])
        v = r['media']['video'] or {}
        t['video_url'] = r['job'].get('video') or t['video_url']
        t |= {k: ' '.join(t[k].split()) for k in ('title', 'subtitle', 'conference', 'track')}
        put('talks', t | dict(duration=round(r['media']['duration']), width=v.get('width', 0), height=v.get('height', 0),
                              language=speech.get('language', '') if speech.get('sentences') else '',
                              language_probability=speech.get('heard_probability', 0), speech_seconds=speech.get('speech_seconds', 0),
                              sentences=len(said), slides=len(seen), license=lic, license_source=where, withheld=withheld,
                              transcribed=r['finished']))
        for s in said:
            put('speech', dict(talk_id=t['talk_id'], language=speech['language'], **s))
        for s in seen:
            put('slides', dict(talk_id=t['talk_id'], start=s['start'], end=s['end'], text='\n'.join(s['lines']), lines=s['lines'],
                               confidence=s['confidence'], boxes=[dict(zip(('left', 'top', 'right', 'bottom'), (max(x, 0) for x in b))) for b in s['boxes']]))
        for s in [] if withheld else r.get('subtitles', []):
            for a, b, text in cues(s.get('body', '')):
                put('subtitles', dict(talk_id=t['talk_id'], language=s['language'] or '', url=s['url'], state=s.get('state') or '', start=a, end=b, text=text))
    print(n)


if __name__ == '__main__':
    main()
