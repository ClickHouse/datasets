# VNDB — the visual novel database

Every visual novel, release, character, producer and staff credit catalogued by
[VNDB](https://vndb.org), along with what its users contributed: 10.8 million list entries,
2 million votes, 1.9 million tag votes and 3 million character trait assignments. Taken from
VNDB's nightly database export and replaced whole every day.

- Source: [VNDB database dumps](https://vndb.org/d14), `vndb-db-latest.tar.zst` (190 MB
  compressed, 1.2 GB of PostgreSQL COPY files) and `vndb-votes-latest.gz`
- Coverage: the whole public database, 68,419 visual novels on 2026-11-28
- Updates: daily, after VNDB's 08:00 UTC export
- License: **ODbL 1.0** for the database and **DbCL 1.0** for its contents, except
  `vndb_anime` (**CC BY-NC-SA 4.0**, from AniDB) and `vndb_wikidata` (**CC0**). The four texts
  are in this directory: [`LICENSE-ODBL.txt`](LICENSE-ODBL.txt), [`LICENSE-DBCL.txt`](LICENSE-DBCL.txt),
  [`LICENSE-CC-BY-NC-SA.txt`](LICENSE-CC-BY-NC-SA.txt), [`LICENSE-CC0.txt`](LICENSE-CC0.txt)

## Tables

There are 51 tables named `vndb_<name>`, one for each table in the export, plus `vndb_votes`
and the loader's ledger `vndb_snapshot`. The main ones:

| Table | Rows | Description |
|---|---|---|
| `vndb_vn` | 68,419 | visual novels: original language, rating, votes, length, description |
| `vndb_vn_titles` | 79,234 | titles per language, original script and romanised |
| `vndb_releases` | 162,482 | releases: date, resolution, age rating, voicing, engine, barcode |
| `vndb_releases_vn` | 173,644 | which visual novels each release contains |
| `vndb_chars` | 174,595 | characters, with measurements, birthday and spoiler-protected gender |
| `vndb_chars_vns` | 205,851 | which characters appear where, and in what role |
| `vndb_chars_traits` | 3,088,860 | traits assigned to characters |
| `vndb_producers` | 31,111 | developers and publishers |
| `vndb_staff`, `vndb_staff_alias`, `vndb_vn_staff`, `vndb_vn_seiyuu` | | people, their names, their credits, voice roles |
| `vndb_tags`, `vndb_tags_vn` | 3,020 / 1,921,565 | the tag vocabulary and every individual tag vote |
| `vndb_ulist_vns` | 10,761,632 | users' lists: added, started, finished, vote, labels |
| `vndb_votes` | 2,067,981 | the separate vote export |
| `vndb_vn_length_votes` | 128,459 | play time reported by users, in minutes |
| `vndb_users` | 147,505 | users who have not opted out of the export |
| `vndb_anime` | 2,083 | anime linked to visual novels, with AniDB, ANN and MyAnimeList ids |
| `vndb_wikidata` | 11,342 | identifiers on other sites (Steam, MobyGames, MusicBrainz…) via Wikidata |

Every table's `.sql` file has a description; VNDB describes the export itself at
[vndb.org/d14](https://vndb.org/d14).

## Identifiers carry a letter

Ids are strings with a type prefix, exactly as on the site: `v17` is a visual novel
(https://vndb.org/v17), `r` a release, `c` a character, `p` a producer, `s` staff, `g` a tag,
`i` a trait, `u` a user. So joins are on strings, and `concat('https://vndb.org/', id)` is a link.
The exceptions are the tables keyed by an integer: `vndb_anime` (the AniDB id), `vndb_wikidata`
(the Wikidata Q number), `vndb_extlinks`, `vndb_drm` and `vndb_engines`.

## Things that look like numbers but are not

- **`released`** is an integer `YYYYMMDD` with `99` for what is not known: `20240399` is March
  2024, `20249999` is 2024, and `99999999` is "to be announced".
- **`c_rating`** is VNDB's Bayesian rating times 100, and NULL when a title has too few votes.
  `c_average` is the plain mean, also times 100.
- **Votes** are 10 to 100, shown on the site divided by ten.
- **`length`** on `vndb_vn` is an editor's category, 1 (very short) to 5 (very long), with 0
  meaning not set; the play times users actually report are in `vndb_vn_length_votes`.

## Two vote tables that disagree

`vndb_votes` (2,067,981 rows) is VNDB's separate vote file; `vndb_ulist_vns.vote` (2,177,260
non-null on 2026-11-28) is the vote column of the list export. VNDB does not document why they
differ. Both are published as they come.

## How it is loaded

The export's own `schema_plain.sql` drives everything: [`convert.py`](convert.py) maps each
PostgreSQL type to a ClickHouse one (enums become `LowCardinality(String)`, arrays become
`Array`, and a NULL array becomes `[]`), and the committed `.sql` files were generated from that
mapping. Before each load the export's schema is compared with the tables, so a column VNDB adds,
drops or retypes stops the load rather than shifting data into the wrong column. COPY text and
TabSeparated share their escaping, so everything except arrays passes through byte for byte.

Each table is replaced through a staging table, and its content hash goes into `vndb_snapshot`. A
table whose content has not changed since the last export is not swapped again, but still gets
its ledger row; `SELECT * FROM vndb_snapshot FINAL ORDER BY dump DESC, table` shows what each
day changed.

## Privacy and withdrawals

The export includes users' lists and votes. Users can opt out, and VNDB asks republishers to
"synchronise regularly and remove data that is not present anymore". The daily full replace
does exactly that: anything withdrawn upstream is gone from these tables the next day. Do not
build anything that keeps old copies of the user tables.

## Descriptions have their own licences

VNDB notes that the `description` columns of `vndb_vn` and `vndb_chars` are "gathered from
various online sources and may be subject to separate license conditions". They are included,
as VNDB includes them in its own export; quote them with that in mind.

## See also

- [`anime_offline_database`](../anime_offline_database/) — `vndb_anime.id` is an AniDB id and
  `mal_id` a MyAnimeList one; both appear in its `anidb_id` and `myanimelist_id` columns
- [`mangabaka`](../mangabaka/) — manga and light novels, many of them adapted from or into
  visual novels
