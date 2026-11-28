#!/usr/bin/env python3
"""manami-project's anime-offline-database.jsonl -> JSONEachRow for anime_offline_database.

    convert.py < anime-offline-database.jsonl > rows.jsonl

The first line of the file is metadata (licence, repository, lastUpdate); every later line is one
anime. The release tag (`2026-27`, year and week) is read from the metadata's `$schema` URL,
which points into the tagged tree. Rows are flattened to exactly the table's columns, and a key
this script does not know about stops the conversion: ClickHouse's JSONEachRow fills a missing
column with its default without a word, so the only safe place to notice a schema change is here.

The ids on the four sites people join on most are pulled out of `sources` into arrays - arrays,
because a few dozen entries list two ids from the same site (two Kitsu pages for one show).
"""

import json
import re
import sys

KNOWN = {'sources', 'title', 'type', 'episodes', 'status', 'animeSeason', 'picture', 'thumbnail',
         'duration', 'score', 'synonyms', 'studios', 'producers', 'relatedAnime', 'tags'}
SITES = {
    'myanimelist_ids': re.compile(r'^https://myanimelist\.net/anime/(\d+)$'),
    'anilist_ids': re.compile(r'^https://anilist\.co/anime/(\d+)$'),
    'anidb_ids': re.compile(r'^https://anidb\.net/anime/(\d+)$'),
    'kitsu_ids': re.compile(r'^https://kitsu\.app/anime/(\d+)$'),
}
UNIT_SECONDS = {'SECONDS': 1, 'MINUTES': 60, 'HOURS': 3600}


def main():
    meta = json.loads(sys.stdin.readline())
    if 'lastUpdate' not in meta or 'license' not in meta:
        sys.exit('the first line is not the metadata line: %r' % meta)
    m = re.search(r'/refs/tags/([^/]+)/', meta.get('$schema', ''))
    if not m:
        sys.exit('no release tag in $schema: %r' % meta.get('$schema'))
    release = m.group(1)
    last_update = meta['lastUpdate']
    if not re.fullmatch(r'\d{4}-\d{2}-\d{2}', last_update):
        sys.exit('lastUpdate is not a date: %r' % last_update)
    n = 0
    out = sys.stdout
    for line in sys.stdin:
        o = json.loads(line)
        n += 1
        extra = set(o) - KNOWN
        if extra:
            sys.exit('line %d: keys this converter does not know: %s' % (n + 1, sorted(extra)))
        season = o['animeSeason']
        if set(season) - {'season', 'year'}:
            sys.exit('line %d: animeSeason has %s' % (n + 1, sorted(season)))
        duration = o.get('duration')
        seconds = None
        if duration is not None:
            seconds = duration['value'] * UNIT_SECONDS[duration['unit']]
        score = o.get('score') or {}
        if set(score) - {'arithmeticGeometricMean', 'arithmeticMean', 'median'}:
            sys.exit('line %d: score has %s' % (n + 1, sorted(score)))
        row = {
            'title': o['title'],
            'type': o['type'],
            'episodes': o['episodes'],
            'status': o['status'],
            'season': season['season'],
            'year': season.get('year'),
            'duration_seconds': seconds,
            'score_arithmetic_geometric_mean': score.get('arithmeticGeometricMean'),
            'score_arithmetic_mean': score.get('arithmeticMean'),
            'score_median': score.get('median'),
            'synonyms': o['synonyms'],
            'studios': o['studios'],
            'producers': o['producers'],
            'tags': o['tags'],
            'sources': o['sources'],
            'related_anime': o['relatedAnime'],
            'picture': o['picture'],
            'thumbnail': o['thumbnail'],
            'release': release,
            'last_update': last_update,
        }
        for col, rx in SITES.items():
            row[col] = [int(m.group(1)) for m in map(rx.match, o['sources']) if m]
        out.write(json.dumps(row, ensure_ascii=False) + '\n')
    if n == 0:
        sys.exit('no anime in the file')
    print(n, file=sys.stderr)


if __name__ == '__main__':
    main()
