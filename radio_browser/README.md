# radio_browser — the Radio Browser directory of ~54,000 internet radio stations, snapshotted daily, with its clicks, checks and edits

[Radio Browser](https://www.radio-browser.info) is the community-maintained directory of internet
radio streams behind many player apps (RadioDroid, Home Assistant and moOde among them). Anyone can add or correct a station; the service checks every stream
periodically, counts clicks when an app starts one, and lets listeners vote.

- Source: the API, <https://api.radio-browser.info> (one server, `de1.api.radio-browser.info`, at the
  time of writing, found through `all.api.radio-browser.info/json/servers`), and the daily backups at
  <https://backups.radio-browser.info/>
- Coverage: the whole directory, every station including the ones whose stream is broken
  (`hidebroken=false`). History as far back as the source keeps any: backups from 2026-08-11, edits
  from 2026-01-14, checks for 14 days, clicks for 24 hours (see below)
- Updates: every six hours (clicks and edits); the station snapshot, the checks and the backups once
  a day within those runs
- License: the station data is **public domain**; the server software is AGPL-3.0. See below.

## Tables

| Table | Rows | Description |
|---|---|---|
| `radio_browser_stations` | ~54,000 a day (measured: 54,002 on 2026-11-28) | every station, every day: all API fields, so votes, clicks and check status become time series |
| `radio_browser_backups` | ~5.4 M at first load (measured: 62,125 and 62,188 for the first two files; 53,909 for the latest), +54,000 a day | Radio Browser's own daily dumps since 2026-08-11, eleven columns |
| `radio_browser_changes` | 118,850 at first load (measured), +~200 a day | every version of every station since the database was rebuilt in January 2026 |
| `radio_browser_clicks` | ~250,000 a day (measured: 250,457 in the 24 h to 2026-11-28 22:00), ~90 M a year | every listen an app reported: station and time |
| `radio_browser_checks` | 108,379 at first load (measured), +~5,500 a day | every stream check: did it play, codec, bitrate, latency, server software, the stream's own metadata |
| `radio_browser_loads` | one per unit | the ledger: a snapshot day, a backup file, or a run of one of the three logs |

Columns are documented in each `.sql` file.

## How each part is loaded, and what the source keeps

**The stations** (`/json/stations?hidebroken=false`) are the present state of the directory and nothing
else; each station's `votes`, `clickcount` (clicks in the last 24 hours), `lastcheckok`, `codec` and
`bitrate` are overwritten in place. Taking the whole list once a UTC day and keeping every day is what
makes them a time series. It is read in six pages of 10,000 ordered by `stationuuid`: the single
request the API allows is 62 MB that the server takes thirty seconds to three minutes to build, and
the proxy in front of it gave four 502s in a row on 2026-11-28 before the fifth succeeded. Each day
is checked against `/json/stats` (stations plus stations_broken, fetched just before) and must be
within 3% of it, or the day is not loaded.

**The backups** are the only history of the directory from before this collection started. The
site keeps the last 90 daily files and deletes the oldest every day, so the first load takes all 90
and each update takes the new one; what had rotated away before 2026-11-28 (anything before
2026-08-11) is gone. They are thin — name, stream URL, homepage, favicon, tags, country,
subdivision, language codes, coordinates — and carry no votes, clicks, codecs or check results. Two
things stand out in them: the directory shrank from about 62,000 stations in August to 54,000 in
November, and a day is missing here and there (2026-09-03, for one), which is the source, not us.

**The edits** (`/json/stations/changed`) are every version of every station, each one the station's
editable fields after that edit. The history begins on 2026-01-14: the current database was
populated then, and 87,318 rows stamped 2026-01-14 and 2026-01-15 are that import rather than edits.
Since then it is a few thousand versions a month and rising: 1,318 in the rest of January, 7,066
in November. The source drops a station's versions when the station
is deleted (on 2026-11-28 it covered exactly the 53,999 stations that existed); this table keeps
what it has seen.

**The clicks** (`/json/clicks`) are what apps report when a listener starts a stream: station and
time, no listener identity. The server deletes them after 24 hours (`clicks_timeout_seconds` =
86400 in [`/json/config`](https://de1.api.radio-browser.info/json/config)), so there is no backfill:
this table starts on the day its collector started, and the collector runs every six hours so that
three missed runs in a row still lose nothing. The monitor checks for empty hours, which do not
happen in this traffic (the quietest hour of the 24 to 2026-11-28 21:00 had 5,846 clicks, the
busiest 13,419), and compares a day's clicks with the server's own `clicks_last_day`.

**The checks** (`/json/checks`) are kept for 14 days (`checks_timeout_seconds` = 1209600), and each
station is checked about every ten days in sweeps, so the endpoint holds the last two checks of each
station. Its order does not follow time in a way a cursor can use, so it is read whole once a day
(eleven pages, 75 MB) into a ReplacingMergeTree on `checkuuid`.

The three logs are read 10,000 rows at a time with the API's `last<kind>uuid` cursor — a bigger page
gets a 502 — and a cursor the server no longer has makes it start from the oldest row, so runs
overlap and never skip. That is why those three tables are ReplacingMergeTree on their uuid: count
them with `FINAL`.

Politeness: one request at a time, a second between pages, a descriptive User-Agent as the API asks,
and a run that stops (`die`) when a request fails five times with growing pauses, rather than going
on through its work list. A typical six-hourly run is about ten requests; the daily one adds about
twenty more and ~140 MB.

## License

The **station data is public domain.** The maintainer (segler-alex) stated on the project's site:
"Data license: public domain, software license: GPL, server software: open source" and "I give all
the rights I have at the accumulated data to the public domain" — quoted in the
[moOde audio forum, 2024-01-25](https://moodeaudio.org/forum/showthread.php?pid=51463), when moOde
asked whether there was a license for the API. [DOKK's entry for the site](https://dokk.org/radio-browser.info)
says the same: "All the data is released in the public domain." The current site
(radio-browser.info) is a JavaScript application and its text could not be checked directly on
2026-11-28; the API documentation says only that the service "can be used freely but without
guarantee to work".

The **software** is free software: [radiobrowser-api-rust](https://gitlab.com/radiobrowser/radiobrowser-api-rust)
and its predecessor [radiobrowser-api](https://github.com/segler-alex/radiobrowser-api) are
AGPL-3.0 per their repositories (the maintainer's own words above say GPL).
None of it is redistributed here.

The station names, logos (`favicon` is a URL, not an image) and streams themselves belong to the
stations; this dataset carries URLs to them, as the directory does.

## Deliberately left out

- **Check steps** (`/json/checksteps`): the per-URL steps of each check (playlist resolution,
  redirects). Detail of the checker's internals, not of the stations; available per check uuid only.
- **`geo_distance`**: filled in only by a search around a point; NULL in every row of the full list.
- **The ISO 8601 duplicate of every timestamp**: the API gives each time twice; one copy is kept.
- **Streaming servers, tags, languages, countries lists** (`/json/tags` and friends): aggregates of
  the station list, which the tables here reproduce with a GROUP BY.
- **The raw backup files are not mirrored to `raw/`.** The table holds every field of every file;
  the only transformations are the comma lists split into arrays (trimmed, empties dropped) and the
  renamed columns listed in `radio_browser_backups.sql`.

## Load

`lib/run.sh radio_browser populate` loads everything above in about twenty minutes, most of it the 90
backup files (5.5 MB each, ~4 s each including the staging swap) and the station list. `update`
is the same code, every six hours. Smoke-test narrowing only: `RB_MAX_PAGES`, `RB_BACKUPS_LIMIT`,
`RB_FORCE_DAILY` (see `populate/run.sh`).

Each snapshot day and each backup file is built in a staging table and moved in whole, and what is
pending is decided from the table, not the ledger, so a run interrupted between the move and the
ledger write neither loads that unit twice nor leaves the ledger short (the next run writes the
missing ledger row from the table). The three logs go straight into their ReplacingMergeTrees.

## Example

```sql
-- The directory by country today: how many stations, how many of them play, what codec.
SELECT countrycode, count() AS stations, round(100 * avg(lastcheckok), 1) AS pct_working,
       topK(1)(codec)[1] AS codec, sum(clickcount) AS clicks_24h
FROM datasets.radio_browser_stations
WHERE snapshot_date = (SELECT max(snapshot_date) FROM datasets.radio_browser_stations)
GROUP BY countrycode ORDER BY stations DESC LIMIT 20
```

More in [`queries/`](queries/).
