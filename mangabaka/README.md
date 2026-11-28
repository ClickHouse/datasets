# MangaBaka — manga, manhwa, manhua and light novels

> **License: CC BY-NC-SA 4.0** for MangaBaka's own data — non-commercial use, with credit to
> MangaBaka and to the sites the data came from. The per-site entries in `sources` stay under
> each upstream site's terms. See [`LICENSE-mangabaka.txt`](LICENSE-mangabaka.txt). Published
> here for redistribution under those terms.

308,738 active series, Japanese manga, Korean manhwa, Chinese manhua, light novels and
English-language comics, from [MangaBaka](https://mangabaka.org)'s nightly database dump.
Each has its titles in every language, authors and artists, publishers by edition, genres,
6,436 kinds of tag with weights, publication dates, volume and chapter counts, anime
adaptations, a combined rating and popularity rank, and the same series' ids and ratings on
AniList, MyAnimeList, MangaUpdates, Kitsu, Anime-Planet, Shikimori and Anime News Network.

- Source: [MangaBaka data dumps](https://mangabaka.org/developers/dumps),
  `series.full.jsonl.zst` — 590 MB compressed, 5.8 GB of JSON lines
- Coverage: the whole catalogue, 569,267 records on 2026-11-28
- Updates: daily; MangaBaka regenerates the dump every night
- License: **CC BY-NC-SA 4.0**, as above

## Tables

| Table | Rows | Description |
|---|---|---|
| `mangabaka_series` | 569,267 | one series per row, with its nested parts as arrays of named tuples |
| `mangabaka_tags` | 6,436 | the tag vocabulary: name, tree path, level, parent, description |

## Almost half the rows are merge stubs

260,526 rows have `state = 'merged'`: records that turned out to be the same series as another
and were folded into it. They keep their id and title so that old links resolve, point at the
survivor through `merged_with`, and carry no popularity. Filter on `state = 'active'` for nearly
everything; three rows are `deleted`.

## Nested parts are arrays of tuples

`titles`, `publishers`, `tags_v2`, `links_v2`, `relationships_v2` and `sources` are arrays of
named tuples. `ARRAY JOIN` them, or test them in place:

```sql
SELECT title FROM mangabaka_series
WHERE state = 'active' AND arrayExists(s -> s.site = 'my_anime_list' AND s.id = '2', sources)
```

`sources` holds one tuple per upstream site that has the series, with that site's id as a
string (MangaUpdates and Anime-Planet ids are not numbers), its rating, normalised to 0–100 in
`rating_normalized`, and when MangaBaka last read it. These are manga ids, not anime ids, so
they do not join `anime_offline_database`.

The older `secondary_titles` and `relationships` columns are kept as MangaBaka publishes them;
`titles` and `relationships_v2` supersede them.

## Numbers that are strings

`final_volume`, `final_chapter` and `total_chapters` are strings, as in the source. Most are
plain numbers, but nothing promises that. `anime_start` and `anime_end` are free text describing
where an adaptation covers the source: `Vol 1, Chap 1`. `rating` is MangaBaka's own combined
rating on 0–100.

## What was left out

- **The raw upstream API responses.** The `full` dump carries, for each upstream site, the
  complete response MangaBaka got from that site's API: 1.6 GB of the 5.8 GB. That is AniList's,
  MyAnimeList's and the others' data under their terms, not MangaBaka's, and it duplicates what
  `sources` and the other columns already carry. The plain `series` dump does not include it
  either.
- **Resized cover URLs.** `cover.x150`, `x250` and `x350` are thumbnails of `cover_url` on
  MangaBaka's image proxy; the original image and its size, format and blurhash are kept.
- **Tag fields that do not vary.** A tag's name path, level, parent, description and series count
  are the same on every series it is applied to. They are in `mangabaka_tags`, once; each
  series' `tags_v2` keeps only what varies per series: weight (`core`, `defining`, `recurrent`,
  `incidental`, `unweighted`), spoiler and explicit flags, and the tags that implied it.
- `genres_v2`, which is null everywhere. If MangaBaka starts filling it, the conversion stops
  and asks for a column.

## How it is loaded

[`convert.py`](convert.py) checks every key at every level of every record against the list it
knows, and stops on one it does not; ClickHouse's JSON input would otherwise fill a missing
column with defaults silently. Both tables are replaced through staging tables, the vocabulary
first.

## See also

- [`anime_offline_database`](../anime_offline_database/) — the anime side, cross-referenced
  across ten sites
- [`vndb`](../vndb/) — visual novels
- [`ao3`](../ao3/) — fan fiction, much of it written about these series
