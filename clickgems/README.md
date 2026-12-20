# ClickGems — every download from RubyGems.org since 2017

Every time `bundle install`, `gem install`, a CI job or a mirror fetches a `.gem` file from
RubyGems.org, its CDN logs it. This is all of those logs since 2017-06-05, one row per download:
about 263 billion rows on 2026-12-15, growing by 150-250 million a day. It is the data behind
[ClickGems](https://clickgems.clickhouse.com), copied in full, cleaned of the log files ClickGems'
ingestion loaded more than once, with its aggregate tables rebuilt beside it - plus RubyGems.org's
own download counters, daily since 2013, and its public database of gems and versions.

- Source: ClickGems' ClickHouse Cloud service (shared with [ClickPy](../clickpy/)), database
  `rubygems`; RubyGems.org's weekly database dump through
  [rubygems/rubygems-org-db-dumps](https://github.com/rubygems/rubygems-org-db-dumps)
- Updates: daily; a day arrives when it is two days old. The database tables follow the weekly dump

## Where the data comes from

1. RubyGems.org serves gems through Fastly, which streams its request logs - one JSON object per
   request, the client located to a city and the IP dropped - into a GCS bucket
   (`gs://clickhouse-rubygems`), a handful of files per hour.
2. ClickGems loads those files with an S3Queue table into `rubygems.downloads`, parsing the RubyGems
   and Bundler user agent into its parts and the request path into gem, version and platform.
3. This dataset copies that table, removes the replays (below), and rebuilds the aggregates.

The bucket is private, so the Cloud service is the only way to the logs. Two other tables there
are left out on purpose:

- `rubygems.downloads_v2` is a second copy of the same history that stops on 2025-04-03 and is no
  longer fed. Same schema, and on the days compared, the same rows: equal counts, equal numbers of
  distinct rows, equal nulls. Up to 2025-04-03 its per-day row counts match `downloads` everywhere.
- ClickGems' copies of the RubyGems.org database (`rubygems`, `versions`, `gem_downloads`) hold
  every row twice - a ReplacingMergeTree reloaded weekly and not yet merged (473,108 rows for
  236,705 ids in `rubygems`). They are loaded here from the same GitHub CSVs instead, once each.

## Replayed log files

The one thing a plain copy would get wrong. ClickGems' S3Queue runs in unordered mode with
`s3queue_tracked_files_limit = 2000`, and it has loaded some files more than once, so every line of
such a file is in its table two, seven, ten or fifteen times. On 2025-04-15 the hour from 11:00
arrived fifteen times over, the hour from 12:00 ten times, and a seventh of the hour from 13:00
seven times; for one gem, rake, that is 1.58 million rows that day against 0.9 million on the days
around it.

Nothing in a row says which file it came from: a file is a random share of the hour's requests
across every gem and datacenter. But a replay is plain at the level of the hour. Group identical
rows - all 32 columns, the timestamp to the second, the request and response byte counts, the
microsecond timing, the client's coordinates - and in a replayed hour one multiplicity k holds a
large share of the groups (12% to 99% for rake, in every replay found). In an ordinary hour, rows
that repeat at all - the same CI image fetching the same gem in the same second from the same city
with the same byte counts - are under 2% of the groups for rake in every hour of 2017-2026, and
0.1-0.2% at the volumes of 2024 on.

So:

- an hour is **replayed with factor k** when the groups seen exactly k times are at least 8% of
  its groups, and at least 50 of them;
- in such an hour a group seen n times is kept n / k times, k being the largest of the hour's
  factors that divides n; every other group, and every other hour, is kept exactly as it is.

A natural repeat that falls in a replayed hour with a matching count is undercounted by one; at the
rates above that is a few hundredths of a percent of the replayed hours, which are themselves sixteen
hours in eight and a half years. The removed rows are recorded per hour and factor in
`clickgems_downloads_replays`, so what was done can be audited and undone.

The replays begin when ClickGems' current pipeline did (2025-04-14): rake's whole history before
that has none. Measured on 2026-12-15 over rake's history to that day, there are sixteen replayed
hours: 2025-04-15 11:00 (x15, all of the hour), 12:00 (x10, all of it) and 13:00 (x7, a fifth of
it); then factor 2 at 2025-04-16 14:00 and 15:00, 2025-05-08 19:00, nine hours between 2025-07-15
and 2025-07-31, and 2026-06-18 20:00 - a quarter to nine tenths of each hour. For the backfill, the hours and factors are measured once on rake's history (every
file holds rake rows - about 6,800 of them even in the 7x file of 2025-04-15 13:00), and each unit
also runs the detection on its own rows and logs anything the map lacks; the daily update measures each new window on rake the same way and
adds it to the map.

## Gaps at the source

Two days cannot be filled from the source: **2025-12-07** has no rows at all, and **2026-12-04**
has 16,384, against 150-200 million on the days around them. The daily counter in
`clickgems_daily_downloads` stops on 2025-06-04, so it does not cover them either. The low days
around Christmas and New Year are real.

## Tables

ClickGems' `rubygems.<name>` is `clickgems_<name>` here, with two renames: `ruby_minor` is `ruby`
(it holds the full Ruby version), and `gems_downloads_max_min` / `gem_downloads_total` are
`clickgems_downloads_max_min` / `clickgems_downloads_total`, keyed on `gem`.

| Table | Rows (approx.) | |
|---|---|---|
| `clickgems_downloads` | 263 B | one row per download |
| `clickgems_downloads_per_day` | 300 M | per gem and day |
| `clickgems_downloads_per_day_by_version` | 1.7 B | ... and version |
| `clickgems_downloads_per_day_by_version_by_platform` | 1.8 B | ... and gem platform |
| `clickgems_downloads_per_day_by_version_by_ruby` | 3.8 B | ... and Ruby version |
| `clickgems_downloads_per_day_by_version_by_system` | 2.1 B | ... and operating system |
| `clickgems_downloads_per_day_by_version_by_country` | 4 B | ... and country |
| `clickgems_downloads_per_day_by_version_by_{platform,ruby,system}_by_country` | 4-8 B | the three above, by country |
| `clickgems_downloads_by_version`, `_per_month`, `_total`, `_max_min` | | totals, rebuilt after every load |
| `clickgems_downloads_replays` | | the replay rows removed, per hour and factor |
| `clickgems_countries` | 256 | country names as Fastly writes them, and ISO codes |
| `clickgems_daily_downloads` | 617 M | RubyGems.org's own counter per gem and day, 2013-06-27 to 2025-06-04 |
| `clickgems_gem_downloads` | 2.3 M | RubyGems.org's counter per gem and version, now |
| `clickgems_rubygems` | 237 k | every gem name and id |
| `clickgems_versions` | 2.1 M | every version ever pushed, with its gemspec fields |

The aggregates count every row, as ClickGems' do. That is almost always a 200 for a GET of a
`.gem`; about 0.15% are 304s and a handful are HEADs, all in `response_status` and `request`.

Differences from ClickGems' aggregates: `client_country` is part of the key of every `_by_country`
table (ClickGems keys on `country_code` alone, so its summing merges keep an arbitrary name per
row), and every aggregate is built from the cleaned rows, so it agrees with `clickgems_downloads`
exactly. `country_code` is ClickGems' mapping - `initcap(lower(client_country))` looked up in
`clickgems_countries` - which leaves about 1% of country groups without a code: "europe (unknown
country)", "taiwan province of china", "Korea, Republic of" and the like.

`clickgems_daily_downloads` is a different instrument from the logs: RubyGems.org's per-gem counter
(the number on a gem's page), sampled once a day by ClickGems until 2025-06-04. Its
`total_downloads` is the counter at the start of the day and `daily_downloads` what it rose by. It
reaches four years further back than the logs and is the natural check on them.

## Loading

`populate/run.sh` pins a cutoff (two days before its first run) and first measures the replay map
on rake, a month at a time (about an hour). It then copies everything up to the cutoff in units of
about 300 million rows - ranges of gems, and date ranges of the gems too big for one - each staged
on the writer's local disk, counted against the source exactly, cleaned, aggregated and checked
there (clean rows plus removed rows equal the source; every aggregate sums to the clean rows), and
inserted into each table with a per-range count afterwards. A unit broken off is deleted by range
and inserted again. The four tables without a date are rebuilt whole from the daily tables at the
end and after every update. At the end, our rows plus the rows removed must equal the source's
count to the row.

`update/run.sh` loads each new day as one unit across every gem. Through the source's sort key,
`(gem, toDate(timestamp))` with no partitions, a day across every gem is found only by the key's
second column: one day selects 1.32 million of the 32.1 million granules, and counting two days ran
over 30 minutes. The table's `order_by_time` projection answers time ranges, but the 64 parts
attached on 2025-12-26 lack it, and any part without it sends the query through the key. So the
update writes its days as a timestamp range and leaves those parts out by name; new rows only ever
go into new parts. The same two-day count then takes 3 seconds, and every loaded window is checked
day by day against the source's `downloads_per_day`; a day that disagrees is counted exactly at
the source instead, since that table falls short of the raw rows on replay days (57 million rows
over 12 days before 2026-12-13). The update records those per-day sums and
reloads a window whole when they move during the next seven runs (the source's queue keeps
receiving files after their day, replays included). It then rebuilds the totals and reloads the
RubyGems.org tables when `rubygems-org-db-dumps` names a new dump.

The design is clickpy's, which found most of what a backfill on this writer runs into; see
`clickpy/lib.sh` for the measurements behind local stages, two big raw slices, deleting rather than
relying on deduplication tokens, and the backfill merge settings.

The source is a production service running at its memory limit: reads are capped at 4 threads and
4 GB, units are retried, and a whole year of the replay measurement would not fit in 4 GB for 2025.

| Variable | Default | |
|---|---|---|
| `CLICKPY_CH_HOST`, `_USER`, `_PASSWORD` | | The Cloud service; `SELECT` on `rubygems.*` |
| `CLICKGEMS_PARALLEL` | 2 | Units at a time |
| `CLICKGEMS_UNIT_ROWS` | 300000000 | Rows per unit (planned once) |
| `CLICKGEMS_READ_STREAMS` | 3 | Cloud connections per unit |
| `CLICKGEMS_STREAM_THREADS` | 2 | Source threads per connection |
| `CLICKGEMS_WIRE` | zstd | Network compression from the source |
| `CLICKGEMS_REPLAY_SHARE` | 0.08 | Share of an hour's groups that marks a replay |
| `CLICKGEMS_REPLAY_MIN_GROUPS` | 50 | ... and the least number of groups |
| `CLICKGEMS_REPLAY_GEM` | rake | The gem the backfill's replay map is measured on |
| `CLICKGEMS_RECHECK_WINDOWS` | 7 | Recent update windows compared with the source on each run |
| `CLICKGEMS_ONLY` | | Load just this unit of the plan, for a smoke test |

## License

The RubyGems.org database dump is published by RubyGems.org for anyone to use, and
`rubygems-org-db-dumps` is MIT. The download logs are RubyGems.org's Fastly logs as ClickGems
receives them; they carry no IP address, only the client's city-level location, user agent and
timing. No licence for redistributing them is published.

## Example queries

See [`queries/`](queries/).
