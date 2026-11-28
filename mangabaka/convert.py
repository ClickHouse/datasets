#!/usr/bin/env python3
"""MangaBaka's series.full.jsonl -> JSONEachRow for mangabaka_series and mangabaka_tags.

    convert.py <outdir> < series.full.jsonl     -> writes series.jsonl and tags.jsonl,
                                                    prints "<series rows>\t<tag rows>"

Every key is accounted for, at every level: a key this script does not know stops the
conversion, because ClickHouse's JSONEachRow fills a missing column with its default and says
nothing, so here is the only place a schema change can be noticed. When MangaBaka adds a field,
add a column for it.

Three things are left out on purpose, and the README says why:
  source.<site>.response  the raw API response MangaBaka got from each upstream site (AniList,
                          MyAnimeList, Kitsu, ...): 1.6 GB of the 5.8 GB, and those sites' data
                          under their terms rather than MangaBaka's
  cover.x150/x250/x350    resized copies of cover.raw on MangaBaka's image proxy
  tag-level fields        a tag's name path, level, parent, description and series count are
                          the same on every series it is applied to; they go to mangabaka_tags
                          once, and each series keeps only what varies per series
"""

import json
import os
import sys
from datetime import datetime, timezone

TOP = {'id', 'state', 'merged_with', 'title', 'native_title', 'romanized_title', 'secondary_titles',
       'titles', 'type', 'status', 'content_rating', 'original_language', 'year', 'published',
       'is_licensed', 'has_anime', 'anime', 'final_volume', 'final_chapter', 'total_chapters',
       'rating', 'popularity', 'authors', 'artists', 'publishers', 'genres', 'genres_v2', 'tags',
       'tags_v2', 'links', 'links_v2', 'relationships', 'relationships_v2', 'description',
       'cover', 'source', 'canonical_url', 'last_updated_at'}
TITLE = {'title', 'language', 'traits', 'is_primary', 'note'}
SECONDARY = {'title', 'type', 'note', 'language'}
PUBLISHER = {'id', 'name', 'type', 'language', 'note', 'canonical_url'}
LINK = {'id', 'url', 'name', 'name_display', 'type', 'language'}
RELATION = {'id', 'to_series_id', 'relation_type', 'chronology', 'is_manual', 'note',
            'published_start_date'}
TAG = {'id', 'name', 'name_path', 'level', 'parent_id', 'is_genre', 'description', 'series_count',
       'content_rating', 'weight', 'is_spoiler', 'is_explicit', 'implied_by_tag_ids'}
TAG_LEVEL = ('name', 'name_path', 'level', 'parent_id', 'is_genre', 'description', 'series_count',
             'content_rating')
SOURCE = {'id', 'cover', 'rating', 'rating_normalized', 'response', 'last_updated_at'}
COVER_RAW = {'url', 'size', 'width', 'height', 'format', 'blurhash', 'thumbhash'}
COVER = {'raw', 'x150', 'x250', 'x350'}
PUBLISHED = {'start_date', 'end_date', 'start_date_is_estimated', 'end_date_is_estimated'}
ANIME = {'start', 'end'}
POPULARITY = {'global', 'type'}
POPULARITY_ONE = {'current', 'history'}


class Bad(Exception):
    pass


def keys(obj, allowed, what):
    extra = set(obj) - allowed
    if extra:
        raise Bad('%s has keys this converter does not know: %s' % (what, sorted(extra)))


def ts(s):
    """'2026-05-01T12:34:56.789+00:00' -> '2026-05-01 12:34:56.789' in UTC, or None."""
    if s is None:
        return None
    d = datetime.fromisoformat(s).astimezone(timezone.utc)
    return d.strftime('%Y-%m-%d %H:%M:%S.') + '%03d' % (d.microsecond // 1000)


def strs(v):
    return [] if v is None else v


def series_row(o, tags):
    keys(o, TOP, 'a series')
    if o.get('genres_v2') is not None:
        raise Bad('genres_v2 is no longer always null - it needs a column')

    published = o.get('published') or {}
    keys(published, PUBLISHED, 'published')
    anime = o.get('anime') or {}
    keys(anime, ANIME, 'anime')

    titles = []
    for t in strs(o.get('titles')):
        keys(t, TITLE, 'a title')
        titles.append({'title': t['title'], 'language': t['language'], 'traits': t['traits'],
                       'is_primary': t['is_primary'], 'note': t['note']})
    secondary = []
    for lang, items in (o.get('secondary_titles') or {}).items():
        for t in items:
            keys(t, SECONDARY, 'a secondary title')
            secondary.append({'language': t.get('language') or lang, 'type': t['type'],
                              'title': t['title'], 'note': t.get('note')})
    publishers = []
    for p in o.get('publishers') or []:
        keys(p, PUBLISHER, 'a publisher')
        publishers.append({k: p[k] for k in ('id', 'name', 'type', 'language', 'note', 'canonical_url')})
    links_v2 = []
    for l in o.get('links_v2') or []:
        keys(l, LINK, 'a link')
        links_v2.append({k: l[k] for k in ('id', 'url', 'name', 'name_display', 'type', 'language')})
    relations = []
    for r in o.get('relationships_v2') or []:
        keys(r, RELATION, 'a relationship')
        relations.append({k: r[k] for k in ('id', 'to_series_id', 'relation_type', 'chronology',
                                            'is_manual', 'note', 'published_start_date')})
    tag_rows = []
    for t in o.get('tags_v2') or []:
        keys(t, TAG, 'a tag')
        level = {k: t[k] for k in TAG_LEVEL}
        tags.setdefault(t['id'], level)
        tag_rows.append({'id': t['id'], 'name': t['name'], 'weight': t['weight'],
                         'is_spoiler': t['is_spoiler'], 'is_explicit': t['is_explicit'],
                         'implied_by_tag_ids': t['implied_by_tag_ids']})
    sources = []
    for site, s in sorted((o.get('source') or {}).items()):
        if s is None:
            continue
        keys(s, SOURCE, 'source.' + site)
        if s.get('id') is None:
            continue        # a slot for a site that has no entry for this series
        sources.append({'site': site, 'id': str(s['id']), 'rating': s.get('rating'),
                        'rating_normalized': s.get('rating_normalized'), 'cover': s.get('cover'),
                        'last_updated_at': ts(s.get('last_updated_at'))})
    cover = o.get('cover') or {}
    keys(cover, COVER, 'cover')
    raw = cover.get('raw') or {}
    keys(raw, COVER_RAW, 'cover.raw')
    pop = o.get('popularity') or {}
    keys(pop, POPULARITY, 'popularity')
    for v in pop.values():
        keys(v, POPULARITY_ONE, 'popularity.*')
    rel_v1 = {}
    for kind, ids in (o.get('relationships') or {}).items():
        rel_v1[kind] = ids or []

    def history(which):
        h = (pop.get(which) or {}).get('history') or {}
        return {k: v for k, v in h.items() if v is not None}

    return {
        'id': o['id'],
        'state': o['state'],
        'merged_with': o.get('merged_with'),
        'title': o['title'],
        'native_title': o.get('native_title'),
        'romanized_title': o.get('romanized_title'),
        'type': o['type'],
        'status': o['status'],
        'content_rating': o['content_rating'],
        'original_language': o.get('original_language'),
        'year': o.get('year'),
        'published_start_date': published.get('start_date'),
        'published_start_date_is_estimated': published.get('start_date_is_estimated'),
        'published_end_date': published.get('end_date'),
        'published_end_date_is_estimated': published.get('end_date_is_estimated'),
        'is_licensed': o['is_licensed'],
        'has_anime': o['has_anime'],
        'anime_start': anime.get('start'),
        'anime_end': anime.get('end'),
        'final_volume': o.get('final_volume'),
        'final_chapter': o.get('final_chapter'),
        'total_chapters': o.get('total_chapters'),
        'rating': o.get('rating'),
        'popularity_global': (pop.get('global') or {}).get('current'),
        'popularity_type': (pop.get('type') or {}).get('current'),
        'popularity_global_history': history('global'),
        'popularity_type_history': history('type'),
        'authors': strs(o.get('authors')),
        'artists': strs(o.get('artists')),
        'genres': strs(o.get('genres')),
        'tags': strs(o.get('tags')),
        'tags_v2': tag_rows,
        'titles': titles,
        'secondary_titles': secondary,
        'publishers': publishers,
        'links': strs(o.get('links')),
        'links_v2': links_v2,
        'relationships': rel_v1,
        'relationships_v2': relations,
        'sources': sources,
        'description': o.get('description'),
        'cover_url': raw.get('url'),
        'cover_width': raw.get('width'),
        'cover_height': raw.get('height'),
        'cover_size': raw.get('size'),
        'cover_format': raw.get('format'),
        'cover_blurhash': raw.get('blurhash'),
        'cover_thumbhash': raw.get('thumbhash'),
        'canonical_url': o['canonical_url'],
        'last_updated_at': ts(o['last_updated_at']),
    }


def main():
    outdir = sys.argv[1]
    os.makedirs(outdir, exist_ok=True)
    tags = {}
    n = 0
    with open(os.path.join(outdir, 'series.jsonl'), 'w', encoding='utf-8') as out:
        for line in sys.stdin:
            n += 1
            try:
                row = series_row(json.loads(line), tags)
            except (Bad, KeyError, ValueError) as e:
                sys.exit('line %d: %s: %s' % (n, type(e).__name__, e))
            out.write(json.dumps(row, ensure_ascii=False) + '\n')
    if n == 0:
        sys.exit('no series in the input')
    with open(os.path.join(outdir, 'tags.jsonl'), 'w', encoding='utf-8') as out:
        for tid in sorted(tags):
            out.write(json.dumps(dict(id=tid, **tags[tid]), ensure_ascii=False) + '\n')
    print('%d\t%d' % (n, len(tags)))


if __name__ == '__main__':
    main()
