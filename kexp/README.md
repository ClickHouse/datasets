# kexp — every play on KEXP 90.3 FM Seattle since 2001: songs, DJs, shows, MusicBrainz ids

KEXP is a listener-supported radio station in Seattle, known for its DJs choosing what they play
and for its in-studio live sessions. It publishes its whole playlist through a public API, back to
the night of 31 December 2000. This dataset contains every play, every show (one DJ shift), and the
station's hosts, programs and weekly schedule.

Most plays since the late 2010s carry **MusicBrainz ids** for the recording, release, release
group, artists and labels, so the [`musicbrainz`](../musicbrainz/README.md) dataset in this
collection joins straight on: `kexp_plays.recording_id = musicbrainz_recording.gid`, `release_id`
to `musicbrainz_release.gid`, `release_group_id` to `musicbrainz_release_group.gid`, each element of
`artist_ids` to `musicbrainz_artist.gid`, and `label_ids` to `musicbrainz_label.gid`.

## Source

The KEXP API, version 2: https://api.kexp.org/v2/, with five endpoints:

| endpoint | what | size on 2026-11-28 |
|---|---|---|
| `/v2/plays/` | every song and airbreak | about 3.3 million (estimated; no count is given) |
| `/v2/shows/` | one DJ shift on one program | 68,287 (the API's count) |
| `/v2/hosts/` | DJs | 106 |
| `/v2/programs/` | named programs (Variety Mix, The Morning Show, ...) | 41 |
| `/v2/timeslots/` | the weekly schedule | 59 |

Things about the API that shaped the loader, all checked on 2026-11-28:

- **plays returns no `count`**, and its offset paging stops at offset 2,649,775 whichever way the
  list is sorted: `ordering=airdate` ends on 2020-01-07 and `ordering=-airdate` on 2008-07-12. That
  figure is a cap, not the number of plays, so no single listing reaches every play.
- So plays are read **one UTC day per request** (`airdate_after`/`airdate_before`, about 420 plays
  a day against a page of 1,000). A page that is not full is the whole day. A day that fills the
  page is split in half and asked again. This also avoids offset paging over a sort on `airdate`
  alone, where tied airdates could make a play appear twice or not at all. A month read this way
  (2015-01, 12,620 plays) matched an offset-paged read of the same month id for id.
- `airdate_after` and `airdate_before` are both **inclusive**. Each window keeps only
  `[start, end)` by its own reading of the airdate, so a play on a boundary is counted once.
- Ids are **not chronological**: id 1 aired in 2017, id 414320 is the first play (2000-12-31), and
  id 414319 aired in 2019.
- The plays endpoint ignores `play_type` as a filter. The shows endpoint ignores `ordering` and
  always returns the newest first.
- A request with `limit=1000` takes 1.5 to 3.5 s. A request for one day takes about 1.6 s.

## Licence

**KEXP states no licence or terms of use for its API.** None appears in the API responses or at
api.kexp.org, and we could not find a published policy on reusing the playlist data. The data is
factual (what aired, when) along with DJ-written notes (`comment`, `tagline`), which are KEXP's
text. It is loaded here because the collection's coordinator decided to load it. If KEXP publishes
terms, they decide what happens next. The MusicBrainz ids in the data refer to MusicBrainz's
CC0 core data.

## Coverage and updates

- From 2000-12-31 17:15:17 Pacific (2001-01-01 01:15 UTC, the earliest play the API has) to the
  last daily update. The early years are thin: the first week of 2001 has 61 plays, mostly
  airbreaks. By 2005 the station logged 400 to 800 plays a day.
- **Daily** (`update/run.sh`, 11:25 UTC). Each run reloads the current and the previous UTC month
  whole, about 60 requests, because plays are edited after they air (a DJ attaches the release,
  fixes a name, writes the note the next morning). It also reloads the one month whose ledger row
  is oldest, so the whole archive is re-read about once every ten months and old edits arrive
  eventually. It rebuilds the four small tables, about 72 requests, ten minutes of which go on
  shows.
- A play the API no longer has is looked up by id. If `/v2/plays/<id>/` answers 404, the play gets
  a tombstone row (`is_deleted = 1`). If it answers 200 with a new airdate in another month, the new
  version is inserted and that month is reloaded too. A month with more than 200 vanished plays
  (`KEXP_MAX_VANISHED`) stops the run instead: that looks more like a partial answer from the API
  than a purge.

## Tables

| table | rows | engine / key | what |
|---|---|---|---|
| `kexp_plays` | ~3.3 M (estimated from the id range and ~12,600 plays a month in 2015) | ReplacingMergeTree(fetched_at, is_deleted), ORDER BY id | every play |
| `kexp_shows` | 68,287 | MergeTree, ORDER BY (start_time, id) | every show; `kexp_plays.show_id` joins here |
| `kexp_hosts` | 106 | MergeTree, ORDER BY id | DJs |
| `kexp_programs` | 41 | MergeTree, ORDER BY id | programs |
| `kexp_timeslots` | 59 | MergeTree, ORDER BY (weekday, start_time, id) | weekly schedule |
| `kexp_plays_months` | ~311 | ReplacingMergeTree(loaded_at), ORDER BY month | ledger: plays per UTC month as the API returned them |
| `kexp_lists` | 4 | ReplacingMergeTree(loaded_at), ORDER BY endpoint | ledger: the small tables against the API's own counts |

**Query `kexp_plays` with `FINAL`.** Reloading a month inserts its plays again with a newer
`fetched_at`, and deletions are tombstone rows. FINAL keeps the newest version of each play and
drops deleted ones. Without FINAL, a recently reloaded month is double-counted until merges catch
up. At this size FINAL is cheap.

The table is ordered by `id`, not `airdate`, because a ReplacingMergeTree collapses rows on its
whole sort key. With the airdate in the key, a play whose time was corrected would stay in the table
twice. A minmax index on `airdate` covers time-range queries. `airdate` is stored in
`America/Los_Angeles`, so `toDate(airdate)` and `toHour(airdate)` give the broadcast day and hour in
Seattle.

## What is left out

- The API's `uri`, `show_uri`, `program_uri` and `host_uris` columns are left out. They are the
  ids written as URLs.
- Cover art is kept as `image_uri`/`thumbnail_uri` links, mostly to the Cover Art Archive on
  archive.org. The images themselves are not loaded.
- Nothing is mirrored to `raw/`. The API is the source, and a snapshot of it would be a third copy
  of data whose terms are unstated.

## Loading

```bash
lib/run.sh kexp populate     # the whole archive: ~311 months, ~9,500 requests, about 3 hours, ~0.5 GB
lib/run.sh kexp monitor
```

- `KEXP_JOBS` (default 2) sets how many months load at once. One month is one Python process that
  makes one request at a time, so this is also the number of requests in flight.
- `KEXP_MONTHS=2015-01,2026-11` loads only those months, loaded already or not. It is meant for
  smoke tests and repairs.
- `KEXP_LISTS="hosts programs"` loads only those small tables. The empty string skips them all.

Populate is resumable: a month already in the ledger is skipped, and the current month is always
reloaded. If a month is interrupted between its insert and its ledger row, it is loaded again. The
ReplacingMergeTree turns that repeat into a replacement, so no staging table or `drop_parts_of` is
needed. If a request still fails after two minutes of backoff, a marker is raised: the other
workers stop and the run dies, so the queue is not burned. A record carrying a field the loader does
not know also stops the run, because that is a schema change for a person to look at.

The monitor reconciles every ledger month against `count()` of `kexp_plays FINAL` for that month.
It checks that no month since 2001-01 is missing from the ledger. Because plays have no count to
compare with, it asks the API about 20 random ids: a play the API has must be in the table, and an
id that answers 404 must not be. It also checks freshness, the share of trackplays that carry a
MusicBrainz id, and the small tables against their ledger and the API's count.

## Example queries

```sql
-- One artist over the years, with the DJs who played them most
SELECT toYear(p.airdate) AS year, count() AS plays, countIf(p.is_live) AS live,
       topK(3)(arrayStringConcat(s.host_names, ' & ')) AS top_hosts
FROM kexp_plays AS p FINAL
LEFT JOIN kexp_shows AS s ON s.id = p.show_id
WHERE p.artist = 'Death Cab for Cutie'
GROUP BY year ORDER BY year;

-- Recordings KEXP played most in 2026, with their MusicBrainz names
SELECT r.name, count() AS plays
FROM kexp_plays AS p FINAL
INNER JOIN musicbrainz_recording AS r ON r.gid = p.recording_id
WHERE p.airdate >= '2026-01-01'
GROUP BY r.name ORDER BY plays DESC LIMIT 20;
```

More are in [queries/](queries/).
