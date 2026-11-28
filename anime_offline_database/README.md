# anime-offline-database — every anime, matched across ten sites

41,537 anime, each merged from what MyAnimeList, AniList, AniDB, Kitsu, Anime-Planet, aniSearch,
Anime News Network, LiveChart, Simkl and AnimeCountdown say about it: titles and synonyms,
format, episodes, season, studios, tags, a combined score, and the entry's URL on every site that
has it. From [manami-project's anime-offline-database](https://github.com/manami-project/anime-offline-database).

- Source: the `anime-offline-database.jsonl.zst` asset of the
  [newest release](https://github.com/manami-project/anime-offline-database/releases/latest)
  — 6 MB compressed
- Coverage: everything the project has matched, from 1907 to announced shows of 2033
- Updates: checked weekly; releases are named by year and week (`2026-27`) but have been
  irregular in 2026, and the newest is from 2026-07-04
- License: **ODbL 1.0**, contents under **DbCL 1.0** — see [`LICENSE`](LICENSE)

## Table

| Table | Rows | Description |
|---|---|---|
| `anime_offline_database` | 41,537 | one anime per row, with its ids and URLs on every source site |

## It is mostly a cross-reference

The project exists so that anime ids from different sites can be matched, and that is what the
table is best at. `sources` has every URL; the four id columns pull out the numeric ids people
join on most:

| Column | Entries with one | From |
|---|---|---|
| `myanimelist_ids` | 30,561 | `https://myanimelist.net/anime/<id>` |
| `kitsu_ids` | 22,105 | `https://kitsu.app/anime/<id>` |
| `anilist_ids` | 20,687 | `https://anilist.co/anime/<id>` |
| `anidb_ids` | 14,515 | `https://anidb.net/anime/<id>` |

They are arrays because a few dozen entries list two pages on the same site; use
`has(myanimelist_ids, 5114)` or `ARRAY JOIN`. VNDB's anime links are AniDB ids, so
`vndb_anime` and `vndb_vn_anime` join on `anidb_ids` — see
[`queries/04_visual_novel_adaptations.sql`](queries/04_visual_novel_adaptations.sql).

## The score is not weighted by votes

`score_arithmetic_geometric_mean`, `score_arithmetic_mean` and `score_median` combine the
source sites' scores, each normalised to 1–10. They do not know how many people voted, so a
sequel that has not aired yet, rated by a handful of fans, can sit at a perfect 10. Filter on
`status = 'FINISHED'` and on the number of `sources` before ranking anything. 11,539 entries
have no score at all.

## Names are not normalised

Studios, producers and tags are lower-cased unions of what the sources say, and nothing more:
`toei animation` and `toei animation co., ltd.` are both there, as are `j.c.staff co., ltd.` and
`j.c. staff`. Group by them knowing that.

## How it is loaded

[`convert.py`](convert.py) reads the JSON lines, takes the release tag from the metadata on the
first line, and writes exactly the table's columns; a key it does not recognise stops the load,
because ClickHouse would otherwise fill a missing column with defaults without saying so. The
table is replaced whole through a staging table, and every row records the `release` and
`last_update` it came from. A week with no new release finds the same tag and does nothing.

## See also

- [`vndb`](../vndb/) — visual novels, linked to anime by AniDB id
- [`mangabaka`](../mangabaka/) — manga, manhwa and light novels, with MyAnimeList, AniList and
  Kitsu ids of their own
