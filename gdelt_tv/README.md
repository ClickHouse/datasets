# GDELT TV News Ngrams — every word and phrase spoken on US and international TV news, 2009–2024

GDELT's Television News Ngram 2.0 dataset: how many times each word and each phrase of two to five
words was said, in every ten-minute block of every programme the Internet Archive's
[TV News Archive](https://archive.org/details/tv) recorded and captioned — CNN, Fox News, MSNBC,
the three C-SPANs, BBC News, Al Jazeera, DW, RT, Bloomberg, CNBC, the San Francisco Bay Area
network affiliates and more, 26 recording stations in all. It is built from the closed captions,
so it holds counts, never the transcript.

- Source: <https://blog.gdeltproject.org/announcing-the-television-news-ngram-2-0-dataset/> —
  a daily inventory `https://data.gdeltproject.org/gdeltv3/iatv/ngramsv2/YYYYMMDD.txt` listing
  five gzipped TSV files per programme (`<STATION>_<YYYYMMDD>_<HHMMSS>_<Show>.<n>gram.v2.txt.gz`)
- Coverage: 2009-06-04 to 2024-10-10 — 5,605 days, 1,848,858 programmes, 9,244,233 files
  (measured 2026-11-28 by fetching every inventory from 2008-01-01 to that day)
- Updates: none since 2024-10-10; checked weekly in case it resumes (see below)
- License: GDELT states that "all datasets released by the GDELT Project are available for
  unlimited and unrestricted use for any academic, commercial, or governmental use of any kind
  without fee", and that "you may redistribute, rehost, republish, and mirror any of the GDELT
  datasets in any form. However, any use or redistribution of the data must include a citation to
  the GDELT Project and a link to this website (https://www.gdeltproject.org/)" — the project's
  [terms of use](https://www.gdeltproject.org/about.html#termsofuse). The dataset's own page states
  no separate license. The captions behind it are the Internet Archive's; the n-grams are GDELT's
  non-consumptive derivative of them.

## Tables

| Table | Rows | Description |
|---|---:|---|
| `gdelt_tv_ngrams` | ~28 billion (estimated) | one n-gram in one ten-minute block of one programme, with its count |
| `gdelt_tv_shows` | 1,848,858 (estimated, from the inventories) | one programme: archive identifier, channel, start, captioned length, words |
| `gdelt_tv_days` | 5,605 | the load ledger: one row per completely loaded day, with the inventory's file count |

The n-gram estimate is from the files: rows per file measured on thirteen days across 2009–2024
(1,500 a file in 2009, 3,900 in 2010, 2,700–3,700 since) weighted by each year's file count from
the inventories, over 9.24 million files. The thirteen days merged to 6.8 bytes a row, so roughly
190 GB on disk, against about 190 GB of gzipped source.

### `gdelt_tv_ngrams`

Sorted by `(n, ngram, station, time)`, because the question it exists for is "how often was this
said, where, when": one phrase is one narrow range of the key, even across fifteen years. Name
`n` and `ngram` (or a prefix: `startsWith(ngram, 'president ')` is a range too) and a query reads
megabytes. A query that names no n-gram — the top words of one day — reads the whole of one `n`,
which is billions of rows.

- `count` is the number of times in that block of that programme. Nothing is aggregated on the
  way in: two programmes overlapping one block are two rows, as GDELT publishes them.
- `time` is the start of the ten-minute block in UTC (GDELT aggregates the captions in UTC). A
  programme crossing midnight puts its late blocks on the next day.
- GDELT lower-cases the captions and splits phrases at punctuation, so a 5-gram never spans a full
  stop. The n-grams are stored byte for byte: they are read as raw TSV because some captions
  contain backslashes (`clarifying\and`), which TSV proper would treat as escapes.
- A few source files (BBC News and RT, 2014–2020, e.g. `BBCNEWS_20190908_210000_BBC_News` 1-grams)
  end every line with an extra empty field. The loader drops that one trailing tab, so their rows
  are the same six fields as everywhere else; `gdelt_tv_days.compressed_bytes` is the size of the
  repaired files, a few bytes off the published ones.
- `station` is the channel as GDELT's rows name it. The archive recorded the East Coast feed of
  CNN, Fox News and MSNBC until 2011-05-13 and the West Coast feed (`CNNW`, `FOXNEWSW`, `MSNBCW`)
  from 2011-05-14; the rows call both CNN, FOXNEWS and MSNBC, so a channel is one name across its
  whole history. `gdelt_tv_shows.archive_station` keeps the recording's own name.
- `show` is empty where the archive had no title: every programme of 2009 on the days tested, 40–50%
  of 2011–2012 (mostly C-SPAN, RT and SFGTV), almost none from 2013. It is the title in the
  rows, which can differ from the one in the file name (`Public Affairs Events` for
  `CSPAN_20241009_164000_President_Biden__Vice_President_Harris_Receives_Hurricane_Briefing`).
- `show_start` is the programme's scheduled start from the file name, to the second. It is an
  `ALIAS` over the stored `show_offset` (seconds from the start of the programme to the start of
  the block), which takes 41 MiB where the DateTime took 104 MiB on ten days of 2024 — about a
  byte a row. `SELECT *` leaves an alias out; name it.

### `gdelt_tv_shows`

One row per programme, built from the same files in the same load. `identifier` is the source
file name without its n-gram suffix, which is the programme's identifier in the TV News Archive:
`https://archive.org/details/<identifier>` — where the item still exists; some early ones no longer
do (`CNN_20100220_000000` returns empty metadata). Join to the n-grams on `(station, show_start)`.
`words` (the sum of its 1-gram counts) is the denominator for "mentions per million words", and
`blocks` (ten-minute blocks with captions) is the captioned length. `first_block`/`last_block`
are not the programme's length: a recording can carry stray blocks hours after it ended — a
C-SPAN3 lecture recorded 2024-10-09 07:52 has blocks at 08:00, then 18:40 to 19:20, then 11:10
the next day. A programme whose five files were all empty has no row here, though the ledger counts it.

36 programmes in the archive are listed with fewer than five n-gram files; they are loaded as
listed.

## Loading

```
lib/run.sh gdelt_tv populate --local
```

A day is the unit: its inventory, every file in it (downloaded eight at a time), a `gzip -t` of
each, then one insert of the n-grams, one of the programmes, and the ledger row. A day is recorded
only when every file its inventory lists has arrived intact; a file that is 404 at the source
leaves the day unrecorded and the run fails at the end naming it — `GDELT_TV_ACCEPT_MISSING=<day>`
records it anyway, with `files_loaded < files_listed` for the monitor to show. No 404 has been
seen on the days tested.

Measured 2026-11-28: a 2024 day (2,500 files, 50 MB) takes about 70 seconds to download and 7 to
11 seconds to insert, with a peak of 525 MB of memory for the insert; ten days of October 2024 took
3.5 minutes at three days in flight. Older days are smaller. At the default three days in flight
(24 connections, about 120 files a second on days not already in GDELT's CDN cache) the whole
archive is roughly a day of wall time, two at most, and 9.2 million requests.
Run it under `systemd-run`, not from a session.

**Interrupted loads do not duplicate.** Each day's insert goes in as a single block — and so a
single part, all or nothing — with an `insert_deduplication_token` naming the day, and the populate
script gives both data tables a `non_replicated_deduplication_window` of 20,000 blocks, more than
the archive has days. A day whose insert committed but whose ledger row did not is loaded again on
the next run and the server drops it as a duplicate (verified on the writer: the repeat logs
`DuplicatedInsertedBlocks` and the count does not move). The loader checks that each insert made
at most one part and stops if one ever makes more. To reload a day on purpose, delete it and use
`GDELT_TV_TOKEN_SUFFIX`.

**A refusing source stops the run.** A 403 or 429, an inventory that lists something other than
n-gram files, an insert that loses rows, or five failed days in a row raises a marker that every
worker checks; the run dies on it rather than turning the rest of the queue into warnings. Before
loading, the newest day already in the ledger must still have an inventory, so a source that has
moved cannot pass for an archive with nothing new.

### Why HTTP and not BigQuery

GDELT also publishes the same data as BigQuery tables (`gdelt-bq.gdeltv2.iatv_1gramsv2` to
`iatv_5gramsv2`), which `crux/` shows how to export. That route trades 9.2 million small requests
for five large extracts, but it needs the billing project and GCS staging the BigQuery datasets
use, its scans are billed by the byte on a table this size, and nothing documents whether the
BigQuery copy matches the files. The files are the primary publication, free and anonymous, and
two days of fetching them is acceptable for a frozen archive.

## Updates

The archive stopped publishing on 2024-10-10 — the last inventory lists 690 files against about
2,500 on an ordinary day, and every day since is 404 — which is when the Internet Archive was
breached and took its services down. The n-gram feed has not published a day since.

`update/run.sh` runs weekly and is the populate script: it asks for every day not yet in the
ledger, which costs one 404 per day since 2024-10-10 (about 800 requests) and nothing else. If
GDELT resumes or backfills the gap, the next Monday loads it. It never loads the last four days:
GDELT rewrites the most recent 72 hours of inventories every half hour as programmes finish
processing, and a day loaded inside that window would be recorded complete and never revisited.
The monitor has no freshness check for the same reason — the archive being frozen is not a fault.

## Deliberately left out

- **The 1.0 n-grams**: GDELT's earlier 30-minute unigrams and bigrams per station, a subset of
  what 2.0 has at ten-minute resolution and per programme.
- **The captions themselves**: GDELT publishes only the counts - the dataset is deliberately
  "non-consumptive" - and the captions are the Internet Archive's, not part of this source.
- Nothing from the files is dropped: every row of every listed file is loaded, and the only
  column not stored as published is the programme start, which is stored as an offset and
  recomputed exactly.

## Example

```sql
-- "climate change" per month and channel
SELECT toStartOfMonth(time) AS month, station, sum(count) AS mentions
FROM datasets.gdelt_tv_ngrams
WHERE n = 2 AND ngram = 'climate change'
GROUP BY month, station
ORDER BY month, mentions DESC;
```

More in [queries/](queries/).

Data: The GDELT Project, <https://www.gdeltproject.org/>, from the Internet Archive's TV News Archive.
