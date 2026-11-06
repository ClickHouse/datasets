#!/usr/bin/env python3
"""The cricsheet all-matches zip to two TSV streams: one match a row, one delivery a row.

    cricsheet/convert.py <all_json.zip> <matches.tsv> <deliveries.tsv>

Reads straight out of the zip. 23,241 JSON files and 4 GB unpacked, and unpacking them to disk
first buys nothing: zipfile hands over one member at a time and json.loads wants the whole
member anyway.

A tally goes to stderr at the end: `matches=... deliveries=... skipped=...`.

The match id is the file name. Cricsheet numbers its files from its own database and that
number is the only identifier a match has - there is nothing in the JSON that names it.
"""
import json, sys, zipfile, os

def esc(s):
    """TSV has no escape for a tab or a newline, so they go in the way ClickHouse reads them."""
    if s is None:
        return ''
    return (str(s).replace('\\', '\\\\').replace('\t', '\\t')
            .replace('\n', '\\n').replace('\r', '\\r'))

def arr(items):
    out = []
    for i in items or []:
        out.append("'" + str(i).replace('\\', '\\\\').replace("'", "\\'") + "'")
    return '[' + ','.join(out) + ']'

def main(zip_path, matches_path, deliveries_path):
    z = zipfile.ZipFile(zip_path)
    names = sorted(n for n in z.namelist() if n.endswith('.json'))
    nm = nd = skipped = 0
    with open(matches_path, 'w', encoding='utf-8') as mf, \
         open(deliveries_path, 'w', encoding='utf-8') as df:
        for name in names:
            base = os.path.basename(name)[:-5]
            if not base.isdigit():
                skipped += 1          # the zip carries a README and a few non-match files
                continue
            try:
                d = json.loads(z.read(name))
                info = d['info']
            except Exception:
                skipped += 1
                continue
            mid = int(base)
            dates = info.get('dates') or []
            outcome = info.get('outcome') or {}
            by = outcome.get('by') or {}
            event = info.get('event') or {}
            # `event` is a bare string in the older files and an object in the newer ones.
            if isinstance(event, str):
                event = {'name': event}
            toss = info.get('toss') or {}
            officials = info.get('officials') or {}
            mf.write('\t'.join((
                str(mid), esc(info.get('match_type')), esc(info.get('gender')),
                esc(info.get('team_type')), esc(dates[0] if dates else '1970-01-01'),
                arr(dates), esc(info.get('season')), arr(info.get('teams')),
                esc(info.get('venue')), esc(info.get('city')), esc(event.get('name')),
                str(event.get('match_number', -1) if isinstance(event.get('match_number'), int) else -1),
                str(info.get('balls_per_over', 6)),
                str(info.get('overs', -1) if isinstance(info.get('overs'), int) else -1),
                esc(toss.get('winner')), esc(toss.get('decision')),
                esc(outcome.get('winner')), esc(outcome.get('result')),
                str(by.get('runs', -1)), str(by.get('wickets', -1)),
                esc(outcome.get('method')), arr(info.get('player_of_match')),
                arr(officials.get('umpires')),
            )) + '\n')
            nm += 1

            for i, inn in enumerate(d.get('innings') or [], 1):
                team = inn.get('team', '')
                for ov in inn.get('overs') or []:
                    over = ov.get('over', 0)
                    for b, dl in enumerate(ov.get('deliveries') or [], 1):
                        runs = dl.get('runs') or {}
                        ex = dl.get('extras') or {}
                        wk = (dl.get('wickets') or [{}])[0] if dl.get('wickets') else {}
                        df.write('\t'.join((
                            str(mid), str(i), esc(team), str(over), str(b),
                            esc(dl.get('batter')), esc(dl.get('bowler')), esc(dl.get('non_striker')),
                            str(runs.get('batter', 0)), str(runs.get('extras', 0)),
                            str(runs.get('total', 0)),
                            str(ex.get('wides', 0)), str(ex.get('noballs', 0)),
                            str(ex.get('byes', 0)), str(ex.get('legbyes', 0)),
                            str(ex.get('penalty', 0)),
                            esc(wk.get('kind')), esc(wk.get('player_out')),
                            arr(wk.get('fielders') and [f.get('name', f) if isinstance(f, dict) else f
                                                        for f in wk['fielders']]),
                        )) + '\n')
                        nd += 1
    print('matches=%d deliveries=%d skipped=%d' % (nm, nd, skipped), file=sys.stderr)

if __name__ == '__main__':
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
