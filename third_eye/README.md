# third_eye — TV news chyrons from BBC News, CNN, Fox News and MSNBC, read by OCR once a second since 2017

The Internet Archive TV News Archive's **Third Eye** project points OCR at the "lower third" of
four cable news channels - the strip of text under the presenter that says what the channel has
decided the story is - and publishes what it reads, about once a second per channel, around the
clock, since 25 August 2017. Chyrons are not captions: captions transcribe speech, chyrons are the
editorial line written by each channel's producers, so the same minute on four channels side by
side is the clearest record there is of how differently the news is framed.

- Source: archive.org item [`third-eye`](https://archive.org/details/third-eye) - one raw and one
  filtered TSV per day; listed with sizes and md5s at <https://archive.org/metadata/third-eye>
- Project page and live API: <https://archive.org/services/third-eye.php>; Mastodon bot
  <https://mastodon.archive.org/@tv>
- Coverage: raw feed from 2017-08-25, filtered feed from 2017-09-07, to the present. Channels
  `BBCNEWS`, `CNNW`, `FOXNEWSW`, `MSNBCW` (MSNBC is `MSNOW` from November 2025, after the rename)
- Updates: daily, about five days behind the calendar (see below)

## Licence

**The source states no licence.** Neither the item's metadata (it has no `licenseurl` or `rights`
field) nor the services page says anything about terms of reuse. What the archive does say, on the
item page, is what the data is for:

> The TV News Archive's Third Eye project captures the chyrons–or narrative text–that appear on
> the lower third of TV news screens and turns them into downloadable data and a Mastodon feed for
> research, journalism, online tools, and other projects.

and it asks to hear about uses: "Please contact us with questions, feedback, concerns – and also
to tell us what project you've done with the TV News Archive's Third Eye project:
tvnews@archive.org." The text on screen is the channels' own; the OCR and its curation are the
Internet Archive's. It is loaded here on that invitation, with attribution to the Internet Archive
TV News Archive, and for anything beyond research and journalism you should ask them.

## Tables

| Table | Rows | Description |
|---|---|---|
| `third_eye_chyrons` | ~400 million (estimated) | the raw feed: one OCR reading per channel per second or so |
| `third_eye_toots` | ~9.5 million (estimated) | the filtered feed: at most one clean chyron per channel per minute |
| `third_eye_files` | ~6,400 | the ledger: one row per daily file, with its md5 and two row counts |

Row counts are extrapolated from the files measured on 2026-11-28: the raw feed's first day has
52,185 rows and later days 130,000-200,000 (about 20 MB); the filtered feed 1,500-3,600
rows a day (0.6 MB). The item holds 3,199 raw days (53.0 GB) and 3,186 filtered ones (1.9 GB).

The two tables share their columns: `channel`, `time` (UTC), `duration` (seconds the text stayed
up), `show` (the TV News Archive identifier of the recording, e.g.
`CNNW_20240531_230000_Erin_Burnett_OutFront`), `show_offset` and `text`. Prefixing
`https://archive.org/details/` to `show || '/start/' || show_offset` gives a link that plays that
minute of the broadcast. Both are sorted by `(channel, time)`.

### Raw and filtered: why both

`third_eye_chyrons` is everything the OCR read, garbled readings included - a chyron that stays up
for a minute is a run of rows whose text wobbles between readings, and `duration` says how long
each held. `third_eye_toots` is the Internet Archive's own selection of the "most representative,
clearest chyrons from a 60-second period", which it publishes as the second daily file
(`YYYY-MM-DD-tweets.tsv`, from when the bot was on Twitter) and posts to Mastodon. It is derived,
but it is kept: the selection algorithm is not published and has changed over time, so it cannot
be recomputed from the raw table, and it is much the cleaner text - often with a chyron's second
and third lines joined in. It adds 3% to the size.

The services API at `third-eye.php` serves the same two feeds, seven days per request; the daily
files in the item are its archive, so the API is not used.

### What is in the data, and what is not

- **Gaps are the archive's.** 183 days have no raw file: 2018-05-30, 2021-03-17 to 2021-08-08 (the
  long one), 2021-08-18 to 08-20, 2023-07-10 to 07-11, 2024-10-10 to 11-04 and 2026-01-01 to 01-06.
  Within a day capture varies: three quarters of each channel's seconds on 2020-06-01, but 2021-01-06
  has a quarter of the usual rows and the 2024-11-05 file starts at 07:00. Short outages are
  normal, and the archive answers questions about them at tvnews@archive.org.
  [`queries/06_coverage.sql`](queries/06_coverage.sql) shows the shape - read it before reading a
  trend.
- **Garbled text is the source.** OCR of moving video: `KHUID, nasnugnt, natterles “` is a real
  row. Nothing is cleaned or filtered, because what counts as noise is the user's call.
- **Backslashes in the raw text are literal.** The raw files escape nothing; `ELI/\N` is what the
  OCR read. They are read as raw lines and split on tabs, not as escaped TSV. The filtered files,
  by contrast, are escaped as JSON strings and are decoded - their `\n` become real newlines.
- **Rows of 2017** sometimes have an empty `show` or one without a `/start/` part (`show_offset`
  is then 0).
- **The table runs about five days behind.** The archive uploads a day's files just after midnight
  UTC the next day and rewrites them, complete, a day later; occasionally again days after that.
  Its own upload log (`third-eye_meta.sqlite` in the item) shows 2,700 of 3,182 raw days written
  more than once. So a file is loaded only once its mtime has been still for 72 hours
  (`THIRD_EYE_SETTLE_HOURS`), and a file rewritten after that - md5 no longer matching the
  ledger - has its day replaced by a rebuild of the table, since the storage takes no deletes.
- **Not loaded:** `third-eye_meta.sqlite` (the archive's S3 upload bookkeeping, no data about the
  broadcasts) and the item's illustration images.

## Loading

`populate` reads the item metadata, takes every settled daily file not yet in the ledger, groups
them by kind and month (newest first), downloads each month's files four at a time from the item's
own storage node - building the URL from the metadata's `d1`/`dir`, not following `/download/`,
which redirects to European nodes that often do not connect from here - verifies size and md5,
inserts them into a staging table for the month, checks the staged rows per day against an
independent `awk` count of each file, moves the month in and writes the ledger. A file that cannot
be fetched intact from either node stops the run rather than being skipped.

From this host archive.org gives 0.3-2 MB/s per connection, so the full load - 55 GB - is roughly
6 to 12 hours of downloading at four connections; ClickHouse's share is minutes. The local working
set is one month of files, under 1 GB.

| Variable | Default | |
|---|---|---|
| `THIRD_EYE_JOBS` | 4 | downloads in flight |
| `THIRD_EYE_KIND` | both | `chyrons` or `toots` only |
| `THIRD_EYE_ONLY` | | comma-separated file-name prefixes (`2020-06,2017-08-25`) - smoke tests only |
| `THIRD_EYE_SETTLE_HOURS` | 72 | how long a file must be unchanged before it is loaded |

`update` (daily, 07:30 UTC) is the same script: new, late and rewritten files are all "listed but
not in the ledger at this md5". `monitor` checks the ledger against the item's own file list,
the tables against the ledger day by day, freshness, and the shape of the columns.

## Examples

```sql
-- What each channel's chyron said, minute by minute, as the Capitol was breached.
SELECT time,
       anyIf(text, channel = 'CNNW') AS cnn, anyIf(text, channel = 'FOXNEWSW') AS fox,
       anyIf(text, channel = 'MSNBCW') AS msnbc, anyIf(text, channel = 'BBCNEWS') AS bbc
FROM third_eye_toots
WHERE time >= '2021-01-06 19:00:00' AND time < '2021-01-06 21:00:00'
GROUP BY time ORDER BY time;

-- Hours on screen of a word, per channel per month.
SELECT toStartOfMonth(time) AS month, channel, round(sum(duration) / 3600, 1) AS hours
FROM third_eye_chyrons WHERE match(text, '(?i)\\bIMMIGRA')
GROUP BY month, channel ORDER BY month, channel;
```

More in [`queries/`](queries/): who puts BREAKING on screen first, the programmes behind the
chyrons with clip links, the longest-running banners of election week 2024, and capture coverage.
