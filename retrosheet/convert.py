#!/usr/bin/env python3
"""Retrosheet's alldata.zip to six TSV streams.

    retrosheet/convert.py <alldata.zip> <outdir>

writes games.tsv plays.tsv people.tsv teams.tsv parks.tsv ejections.tsv, and prints a tally
of each to stderr.

The archive holds the same games in several shapes, so each table has one chosen source:

  games      gamelogs/*.txt - the 161-field game log, one line a game, 1871 onward. This is
             the only source with the final score, so it is the game-level table even though
             the event files also carry game information. Five of the logs are postseason and
             all-star rather than a season, and give `game_type` its value.
  plays      events/ postseason/ allstar/ ngl_e/ - the .EV* and .ED* event files, one row a
             `play` record. The boxes/ and ebe/ directories are skipped: their .EB* files hold
             no play records at all, only the box score, and they repeat games that the event
             files already describe.
  the rest   biodata/*.csv, read as given.

The event string is not decoded, and that is deliberate. `7/F7LD` is a fly out to left,
`64(1)3/GDP` a double play, `HR/F78XD.1-H` a home run with a runner scoring - it is a real
grammar, and the tool that parses it properly is Chadwick's cwevent. Stored here is every
structured field around the play, the event string verbatim, and a coarse classification of
its first token, which answers most questions and is honest about the rest.
"""
import csv, io, os, re, sys, zipfile

def esc(s):
    if s is None: return ''
    return (str(s).replace('\\', '\\\\').replace('\t', '\\t')
            .replace('\n', '\\n').replace('\r', '\\r'))

def arr(xs):
    return '[' + ','.join("'" + str(x).replace('\\', '\\\\').replace("'", "\\'") + "'"
                          for x in xs) + ']'

def num(v, default='-1'):
    v = (v or '').strip()
    return v if re.fullmatch(r'-?\d+', v) else default

def ymd(v):
    v = (v or '').strip()
    return '%s-%s-%s' % (v[:4], v[4:6], v[6:8]) if re.fullmatch(r'\d{8}', v) else '1900-01-01'

# Dates that a sort key depends on cannot be null, so they fall back to a sentinel rather
# than to \N. Every ejection in the file does in fact carry a date; this is here so that one
# that does not would load and be visible rather than fail the run.
def mdy_req(v):
    d = mdy(v)
    return '1900-01-01' if d == '\\N' else d

def mdy(v):
    v = (v or '').strip()
    m = re.fullmatch(r'(\d{1,2})/(\d{1,2})/(\d{4})', v)
    return '%s-%02d-%02d' % (m.group(3), int(m.group(1)), int(m.group(2))) if m else '\\N'

# ---------------------------------------------------------------- plays

# The first token of an event string, mapped to something a GROUP BY can use. Everything from
# the first '/' or '.' onward is modifiers and runner advances, and is left in `event`.
#
# The two-letter codes are tested before the one-letter ones, because several of them start
# with a letter that is itself an event: WP is a wild pitch and W a walk, DI is defensive
# indifference and D a double, SB a stolen base and S a single.
PREFIX2 = (('WP', 'wild pitch'), ('PB', 'passed ball'), ('BK', 'balk'),
           ('DI', 'defensive indifference'), ('OA', 'other advance'),
           ('SB', 'stolen base'), ('CS', 'caught stealing'), ('PO', 'picked off'),
           ('FLE', 'foul error'), ('FC', "fielder's choice"),
           ('HR', 'home run'), ('HP', 'hit by pitch'),
           ('IW', 'intentional walk'), ('SHE', 'error'))
LETTER1 = {'H': 'home run', 'K': 'strikeout', 'I': 'intentional walk', 'W': 'walk',
           'E': 'error', 'S': 'single', 'D': 'double', 'T': 'triple', 'C': 'catcher interference'}

def classify(ev):
    # The token ends at the first modifier ('/'), the first runner advance ('.'), the first
    # fielder list in brackets, or the first '+' or ';' joining a second event to it.
    t = re.split(r'[/.+;(]', ev, maxsplit=1)[0].strip()
    if not t or t == 'NP': return 'no play'
    for pre, name in PREFIX2:
        if t.startswith(pre): return name
    if t[0].isdigit(): return 'fielded out'
    return LETTER1.get(t[0], 'other')

EVENT_DIRS = ('events/', 'postseason/', 'allstar/', 'ngl_e/')

def write_plays(z, out):
    names = sorted(n for n in z.namelist()
                   if n.lower().startswith(EVENT_DIRS)
                   and re.search(r'\.(EV[ANER]|ED[AN])$', n, re.I))
    n = 0
    seen_games = set()
    with open(out, 'w', encoding='utf-8') as f:
        for name in names:
            src = os.path.basename(name)
            gid, seq = None, 0
            for row in csv.reader(io.StringIO(z.read(name).decode('latin-1'))):
                if not row: continue
                kind = row[0].strip().lower()
                if kind == 'id':
                    gid = row[1].strip() if len(row) > 1 else None
                    seq = 0
                    # ngl_e/ repeats events/<year>NGL.EVR verbatim; first file to claim a
                    # game id keeps it, and `events` sorts before `ngl_e`.
                    if gid in seen_games: gid = None
                    elif gid: seen_games.add(gid)
                elif kind == 'play' and len(row) >= 7 and gid:
                    seq += 1
                    inning, half, ev = row[1].strip(), row[2].strip(), row[6].strip()
                    f.write('\t'.join([
                        esc(gid), str(seq), inning if inning.isdigit() else '0',
                        half if half in ('0', '1') else '0',
                        esc(row[3].strip()), esc(row[4].strip()), esc(row[5].strip()),
                        esc(ev), esc(classify(ev)), esc(src),
                    ]) + '\n')
                    n += 1
    return n, len(names)

# ---------------------------------------------------------------- games

# Offsets into the 161-field game log, 0-based. The layout is Retrosheet's and is documented at
# https://www.retrosheet.org/gamelogs/glfields.txt - the two 16-field offensive blocks, the
# two 6-field defensive blocks and the two 27-field lineup blocks are read by slice.
VIS_OFF, HOME_OFF = 21, 49       # AB H 2B 3B HR RBI SH SF HBP BB IBB K SB CS GIDP CI
VIS_PIT, HOME_PIT = 38, 66       # pitchers used, individual ER, team ER, WP, balks
VIS_DEF, HOME_DEF = 43, 71       # putouts, assists, errors, passed balls, DP, TP
VIS_LINEUP, HOME_LINEUP = 105, 132

# The five game logs that are not a regular season. Everything else is gl<year>.txt.
GAME_TYPE = {'glas': 'all-star', 'glws': 'world series', 'gllc': 'league championship',
             'gldv': 'division series', 'glwc': 'wild card'}

def write_games(z, out):
    names = sorted(n for n in z.namelist() if re.fullmatch(r'gamelogs/gl.+\.txt', n, re.I))
    n, seen = 0, set()
    with open(out, 'w', encoding='utf-8') as f:
        for name in names:
            stem = os.path.basename(name).lower()[:-4]
            gtype = GAME_TYPE.get(stem, 'regular season')
            for r in csv.reader(io.StringIO(z.read(name).decode('latin-1'))):
                if len(r) != 161: continue
                date, home = ymd(r[0]), r[6].strip()
                # Event files number a doubleheader's games 1 and 2 and everything else 0;
                # the game log writes A and B for a separate-admission pair.
                g = r[1].strip().upper()
                g = {'A': '1', 'B': '2'}.get(g, g if g.isdigit() else '0')
                gid = '%s%s%s' % (home, r[0].strip(), g)
                if gid in seen: continue
                seen.add(gid)

                def block(base, count):
                    return [num(r[base + i]) for i in range(count)]
                def lineup(base):
                    ids, nms, pos = [], [], []
                    for i in range(9):
                        ids.append(r[base + i * 3].strip())
                        nms.append(r[base + i * 3 + 1].strip())
                        pos.append(num(r[base + i * 3 + 2], '0'))
                    return [arr(ids), arr(nms), '[' + ','.join(pos) + ']']

                f.write('\t'.join([
                    esc(gid), date, g, esc(r[2]), gtype,
                    esc(r[3]), esc(r[4]), num(r[5]),            # visitor team, league, game no
                    esc(home), esc(r[7]), num(r[8]),            # home team, league, game no
                    num(r[9]), num(r[10]), num(r[11]),          # scores, outs
                    esc(r[12]), esc(r[13]), esc(r[14]), esc(r[15]),
                    esc(r[16]), num(r[17]), num(r[18]),         # park, attendance, minutes
                    esc(r[19]), esc(r[20]),                     # line scores
                ] + block(VIS_OFF, 16) + [num(r[37])] + block(VIS_PIT, 5) + block(VIS_DEF, 6)
                  + block(HOME_OFF, 16) + [num(r[65])] + block(HOME_PIT, 5) + block(HOME_DEF, 6)
                  + [esc(r[77 + i]) for i in range(12)]         # six umpires, id and name
                  + [esc(r[89 + i]) for i in range(4)]          # two managers
                  + [esc(r[93 + i]) for i in range(6)]          # winning, losing, saving pitcher
                  + [esc(r[99]), esc(r[100])]                   # game winning RBI batter
                  + [esc(r[101 + i]) for i in range(4)]         # two starting pitchers
                  + lineup(VIS_LINEUP) + lineup(HOME_LINEUP)
                  + [esc(r[159]), esc(r[160]), os.path.basename(name)]) + '\n')
                n += 1
    return n, len(names)

# ---------------------------------------------------------------- the biodata csvs

def rows(z, path):
    it = csv.reader(io.StringIO(z.read(path).decode('latin-1')))
    next(it, None)
    for r in it:
        if r and any(x.strip() for x in r):
            yield r

def write_people(z, out):
    n = 0
    with open(out, 'w', encoding='utf-8') as f:
        for r in rows(z, 'biodata/biofile.csv'):
            r = (r + [''] * 33)[:33]
            height = r[22].strip()
            m = re.fullmatch(r'(\d+)-(\d+)', height)
            inches = str(int(m.group(1)) * 12 + int(m.group(2))) if m else '0'
            f.write('\t'.join([esc(r[0]), esc(r[1]), esc(r[2]), esc(r[3]),
                               mdy(r[4]), esc(r[5]), esc(r[6]), esc(r[7]),
                               mdy(r[8]), mdy(r[9]), mdy(r[10]), mdy(r[11]),
                               mdy(r[12]), mdy(r[13]), mdy(r[14]), mdy(r[15]),
                               mdy(r[16]), esc(r[17]), esc(r[18]), esc(r[19]),
                               esc(r[20]), esc(r[21]), inches, num(r[23], '0'),
                               esc(r[24]), esc(r[25]), esc(r[26]), esc(r[27]), esc(r[28]),
                               esc(r[29]), esc(r[32])]) + '\n')
            n += 1
    return n

def write_teams(z, out):
    n = 0
    with open(out, 'w', encoding='utf-8') as f:
        for r in rows(z, 'biodata/teams.csv'):
            r = (r + [''] * 6)[:6]
            f.write('\t'.join([esc(r[0]), esc(r[1]), esc(r[2]), esc(r[3]),
                               num(r[4], '0'), num(r[5], '0')]) + '\n')
            n += 1
    return n

def write_parks(z, out):
    n = 0
    with open(out, 'w', encoding='utf-8') as f:
        for r in rows(z, 'biodata/ballparks.csv'):
            r = (r + [''] * 9)[:9]
            f.write('\t'.join([esc(r[0]), esc(r[1]), esc(r[2]), esc(r[3]), esc(r[4]),
                               mdy(r[5]), mdy(r[6]), esc(r[7]), esc(r[8])]) + '\n')
            n += 1
    return n

def write_ejections(z, out):
    n = 0
    with open(out, 'w', encoding='utf-8') as f:
        for r in rows(z, 'biodata/ejections.csv'):
            r = (r + [''] * 11)[:11]
            f.write('\t'.join([esc(r[0]), mdy_req(r[1]), num(r[2], '0'),
                               esc(r[3]), esc(r[4]), esc(r[5]), esc(r[6]),
                               esc(r[7]), esc(r[8]), num(r[9]), esc(r[10])]) + '\n')
            n += 1
    return n

def main(zip_path, outdir):
    z = zipfile.ZipFile(zip_path)
    j = lambda x: os.path.join(outdir, x)
    g, gfiles = write_games(z, j('games.tsv'))
    p, pfiles = write_plays(z, j('plays.tsv'))
    print('games=%d (%d logs) plays=%d (%d event files) people=%d teams=%d parks=%d ejections=%d'
          % (g, gfiles, p, pfiles, write_people(z, j('people.tsv')),
             write_teams(z, j('teams.tsv')), write_parks(z, j('parks.tsv')),
             write_ejections(z, j('ejections.tsv'))), file=sys.stderr)

if __name__ == '__main__':
    if len(sys.argv) != 3: sys.exit(__doc__)
    main(*sys.argv[1:])
