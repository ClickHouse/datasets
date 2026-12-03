# ClickPy — every download from PyPI since 2016

Every time `pip install`, `uv`, `poetry`, a CI job or a mirror fetches a file from the Python
Package Index, PyPI logs it. This is all of those logs since 2016-01-22, one row per download: 3.79
trillion rows on 2026-11-28, growing by 5-6 billion a day. It is the data behind
[ClickPy](https://clickpy.clickhouse.com) ([source](https://github.com/ClickHouse/clickpy)), copied
in full, with ClickPy's aggregate tables rebuilt beside it.

- Source: ClickPy's ClickHouse Cloud service, database `pypi`, fed from
  [`bigquery-public-data.pypi.file_downloads`](https://packaging.python.org/en/latest/guides/analyzing-pypi-package-downloads/)
- Updates: daily; a day arrives when it is two days old

## Where the data comes from

1. PyPI serves files through Fastly. [linehaul](https://github.com/pypi/linehaul-cloud-function)
   parses the CDN logs into the public BigQuery table `bigquery-public-data.pypi.file_downloads` -
   the client IP resolved to a country and dropped, the user agent parsed into installer, Python,
   OS, libc and CI.
2. ClickPy exports each day to Parquet in a GCS bucket (`gs://clickhouse-pypi`) and loads it into
   its Cloud service, narrowed to the columns here.
3. This dataset copies that table.

Neither earlier step is open to us. The GCS bucket is private, and BigQuery would mean paging 5
billion rows a day through its API - an export needs write access to a table or bucket, which the
collection's service account deliberately does not have (see `docs/bigquery-credentials.md`).

## Tables

ClickPy's `pypi.<name>` is `clickpy_<name>` here, so its queries carry over by renaming.

| Table | Rows | Description |
|---|---|---|
| `clickpy_pypi` | 3.79 T | One row per download: date, project, version, file type, installer, Python minor version, OS, country; libc, CI and file name since 2026-01-08 |
| `clickpy_pypi_downloads` | 2.5 M | Downloads per project |
| `clickpy_pypi_downloads_by_version` | 30 M | … per project and version |
| `clickpy_pypi_downloads_per_month` | | … per project and month, the whole history |
| `clickpy_pypi_downloads_per_day` | 1.1 B | … per project and day |
| `clickpy_pypi_downloads_per_day_by_version` | 8 B | … and version |
| `clickpy_pypi_downloads_per_day_by_version_by_*` | 10-29 B each | … and country, file type, Python version, OS, installer, and pairs of those |
| `clickpy_pypi_downloads_max_min` | 2.5 M | First and last day each project was downloaded |
| `clickpy_projects` | 19 M | One row per distribution file ever uploaded, with its declared metadata |
| `clickpy_project_to_repo_name` | 0.4 M | The GitHub repository each project points at |
| `clickpy_countries` | 249 | Names of the country codes |

**Query the aggregates first.** `clickpy_pypi` is ordered by project and then date, so one
project's history is a contiguous range and cheap; anything across all projects reads trillions of
rows. The aggregates are SummingMergeTree: always `sum(count)`, because rows with one key may not
have been merged yet.

## How it differs from ClickPy

- **The aggregates agree with the raw table, exactly.** They are built here from the raw rows with
  ClickPy's own GROUP BYs, unit by unit as the rows arrive, and each is checked to sum to the raw
  count before it goes in and again in place. ClickPy's are fed by materialized views and have drifted: for
  `clickhouse-connect` up to 2026-11-26, every one of its ten daily aggregates was 33,272 to 61,608
  downloads off the raw count of 415 M, each by a different amount.
- `clickpy_pypi_downloads_per_day_by_version_by_installer_by_type` has `type` in its sort key.
  ClickPy's sums on (project, version, date, installer), so a merge adds a wheel row and an sdist
  row together under one of the two types.
- `clickpy_pypi_downloads_per_month` keeps every month. ClickPy's view only fills the last six.
- `clickpy_project_to_repo_name` is keyed on the PEP 503 normalised name, which is what
  `clickpy_pypi.project` holds, and takes each project's most recent upload that declares a GitHub
  URL. ClickPy keys it on the name as uploaded - 13% of names have a capital, an underscore or a
  dot - so its join to the downloads misses those.
- Low-cardinality columns are `LowCardinality(String)` in every table; ClickPy mixes that with
  `String` for the same column.
- `pypi.posts` (Stack Overflow posts) and ClickPy's dictionaries are not copied; `stackoverflow`
  has the former.

## What the columns mean

- `project` is the normalised project name (lower case, `-` for any run of `-_.`). In
  `clickpy_projects`, `name` is as uploaded.
- `installer` and `system` are what the client's user agent said - so they include browsers,
  `requests`, `bandersnatch` and anything else that downloads, not just installers.
- `python_minor` is empty when the installer did not report a Python version (5-10% of rows).
- `ci` is linehaul's guess from the CI environment variables the installer passes on.
- `libc`, `ci` and `filename` start on 2026-01-08; before that they are empty or `'unknown'`.

## Loading

`populate/run.sh` pins a cutoff (two days before its first run, 2026-11-26) and copies everything
up to it in 2,394 units of up to ~2 billion rows: ranges of projects, and date ranges of the 355
projects too big for one (boto3 alone is 78 billion rows). Each unit is staged on the writer's
local disk, counted against the source, aggregated and checked there, and then inserted into each
table with a deduplication token, so an insert broken off can simply be run again; each table's
rows in the unit's range are counted against the stage before the unit is marked done. The four
tables without a date (`clickpy_pypi_downloads`, `_by_version`, `_per_month`, `_max_min`) are
rebuilt whole from the daily tables at the end and after every update. `update/run.sh` takes the
days after the cutoff the same way, and recounts the newest seven days at the source each night to
catch a day that changed after it was copied.

Staging on R2 instead, as the first version did, cost 1 h 45 min for an 863 M-row unit - OPTIMIZE,
GROUP BYs, CREATE TABLEs and fifteen MOVE PARTITIONs, each slow on object storage. Locally a
254 M-row unit is about two minutes of copy and a minute and a half of insert. Expect one to two
weeks at three units at a time: a ZSTD stream out of Cloud decompresses at ~2.6 M rows/s here.

The source is ClickPy's production service, which serves the site and runs at its memory limit;
reads are capped at 4 threads and 4 GB, and the service kills them now and then for reasons of its
own, so units are retried.

| Variable | Default | |
|---|---|---|
| `CLICKPY_CH_HOST`, `_USER`, `_PASSWORD` | | The Cloud service; `SELECT` on `pypi.*` |
| `CLICKPY_PARALLEL` | 3 | Units at a time; each holds ~4 GiB of writer memory at its peak |
| `CLICKPY_UNIT_ROWS` | 2000000000 | Rows per unit (planned once; changing it later has no effect) |
| `CLICKPY_READ_STREAMS` | 3 | Cloud connections per unit, each a range of the source's sort key; 3 took a unit's copy from ~2.5 to ~5.8 M rows/s |
| `CLICKPY_STREAM_THREADS` | 2 | Source threads per connection |
| `CLICKPY_WIRE` | zstd | `lz4` doubles a stream's speed and multiplies the egress by 3.7 (~34 TiB against ~9 TiB) |
| `CLICKPY_ONLY` | | Load just this unit of the plan, for a smoke test |

## License

linehaul's output is published by the Python Software Foundation as a public BigQuery dataset for
anyone to analyse; ClickPy is Apache-2.0. The download log carries no personal data: no IP address,
only the country.

## Example queries

See [`queries/`](queries/).
