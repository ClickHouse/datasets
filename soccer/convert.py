#!/usr/bin/env python3
"""The Pappalardo soccer-logs release to TSV: events, matches, players, teams, competitions.

    soccer/convert.py <unpacked dir> <out dir>

The release is a handful of JSON files per entity, one per competition for the big two. The
competition a file belongs to is in its name and nowhere inside it, so it is taken from there.

A tally goes to stderr: `events=... matches=... players=... teams=... competitions=...`.
"""
import json, os, sys, glob, csv

def esc(s):
    if s is None:
        return ''
    return (str(s).replace('\\', '\\\\').replace('\t', '\\t')
            .replace('\n', '\\n').replace('\r', '\\r'))

def num(v, default=0):
    """An integer, whatever the source put there.

    Wyscout writes the *string* "null" in some numeric fields - currentTeamId on a few hundred
    players - so `or 0` is not enough: it is a non-empty string and passes straight through."""
    try:
        return int(v)
    except (TypeError, ValueError):
        return default


def arr_num(xs):
    return '[' + ','.join(str(int(x)) for x in xs) + ']'

def comp_of(path):
    """events_European_Championship.json -> European Championship"""
    base = os.path.basename(path)
    return base.split('_', 1)[1].rsplit('.', 1)[0].replace('_', ' ')

def main(src, out):
    os.makedirs(out, exist_ok=True)
    n = {}

    with open(os.path.join(out, 'events.tsv'), 'w', encoding='utf-8') as f:
        c = 0
        for path in sorted(glob.glob(os.path.join(src, 'events_*.json'))):
            comp = comp_of(path)
            for e in json.load(open(path, encoding='utf-8')):
                pos = e.get('positions') or []
                s = pos[0] if len(pos) > 0 else {}
                t = pos[1] if len(pos) > 1 else {}
                sub = e.get('subEventId')
                try:
                    sub = int(sub)
                except (TypeError, ValueError):
                    sub = -1
                f.write('\t'.join((
                    str(num(e['id'])), str(num(e['matchId'])), esc(comp), str(num(e['teamId'])),
                    str(num(e.get('playerId'))), esc(e.get('matchPeriod')),
                    repr(float(e.get('eventSec') or 0.0)),
                    esc(e.get('eventName')), esc(e.get('subEventName')),
                    str(e.get('eventId') or 0), str(sub),
                    str(int(s.get('x', 0))), str(int(s.get('y', 0))),
                    str(int(t['x'])) if 'x' in t else '\\N',
                    str(int(t['y'])) if 'y' in t else '\\N',
                    arr_num(tag['id'] for tag in (e.get('tags') or [])),
                )) + '\n')
                c += 1
        n['events'] = c

    with open(os.path.join(out, 'matches.tsv'), 'w', encoding='utf-8') as f:
        c = 0
        for path in sorted(glob.glob(os.path.join(src, 'matches_*.json'))):
            comp = comp_of(path)
            for m in json.load(open(path, encoding='utf-8')):
                td = m.get('teamsData') or {}
                # teamsData is keyed by team id, with a `side` of 'home' or 'away'.
                home = away = None
                for tid, side in td.items():
                    if side.get('side') == 'home': home = (int(tid), side)
                    elif side.get('side') == 'away': away = (int(tid), side)
                if home is None or away is None:
                    pair = sorted(td.items())
                    home = home or (int(pair[0][0]), pair[0][1])
                    away = away or (int(pair[-1][0]), pair[-1][1])
                f.write('\t'.join((
                    str(num(m['wyId'])), esc(comp), str(num(m.get('seasonId'))),
                    str(num(m.get('roundId'))), str(num(m.get('gameweek'))),
                    esc((m.get('dateutc') or '1970-01-01 00:00:00')[:19]),
                    esc(m.get('label')), esc(m.get('venue')), esc(m.get('duration')),
                    str(num(m.get('winner'))),
                    str(home[0]), str(away[0]),
                    str(num(home[1].get('score'))), str(num(away[1].get('score'))),
                )) + '\n')
                c += 1
        n['matches'] = c

    with open(os.path.join(out, 'players.tsv'), 'w', encoding='utf-8') as f:
        players = json.load(open(os.path.join(src, 'players.json'), encoding='utf-8'))
        for p in players:
            role = p.get('role') or {}
            f.write('\t'.join((
                str(p['wyId']), esc(p.get('shortName')), esc(p.get('firstName')),
                esc(p.get('lastName')), esc(p.get('birthDate')),
                esc((p.get('birthArea') or {}).get('name')),
                esc((p.get('passportArea') or {}).get('name')),
                esc(role.get('code2')), esc(role.get('name')), esc(p.get('foot')),
                str(num(p.get('height'))), str(num(p.get('weight'))),
                str(num(p.get('currentTeamId'))),
            )) + '\n')
        n['players'] = len(players)

    with open(os.path.join(out, 'teams.tsv'), 'w', encoding='utf-8') as f:
        teams = json.load(open(os.path.join(src, 'teams.json'), encoding='utf-8'))
        for t in teams:
            f.write('\t'.join((
                str(num(t['wyId'])), esc(t.get('name')), esc(t.get('officialName')),
                esc((t.get('area') or {}).get('name')), esc(t.get('city')), esc(t.get('type')),
            )) + '\n')
        n['teams'] = len(teams)

    with open(os.path.join(out, 'competitions.tsv'), 'w', encoding='utf-8') as f:
        comps = json.load(open(os.path.join(src, 'competitions.json'), encoding='utf-8'))
        for c_ in comps:
            f.write('\t'.join((
                str(num(c_['wyId'])), esc(c_.get('name')),
                esc((c_.get('area') or {}).get('name')), esc(c_.get('format')), esc(c_.get('type')),
            )) + '\n')
        n['competitions'] = len(comps)

    with open(os.path.join(out, 'tags.tsv'), 'w', encoding='utf-8') as f:
        rows = list(csv.DictReader(open(os.path.join(src, 'tags2name.csv'), encoding='utf-8')))
        for r in rows:
            f.write('\t'.join((r['Tag'], esc(r['Label']), esc(r['Description']))) + '\n')
        n['tags'] = len(rows)

    print(' '.join('%s=%d' % kv for kv in n.items()), file=sys.stderr)

if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(*sys.argv[1:])
