# HTTP Archive from BigQuery: structure, size, time

An assessment. Nothing is loaded. Measured 2026-12-09 from the writer, as
`crux-reader@clickhouse-public-datasets`, using BigQuery metadata only (`__TABLES__`,
`INFORMATION_SCHEMA.PARTITIONS`, `bq show`, dry runs). It cost nothing.

## What exists

The `httparchive` project has nine datasets left. The legacy ones (`pages`, `requests`,
`response_bodies`, `lighthouse`, `summary_pages`, `summary_requests`, `technologies`, `all`) are
**gone**. All of the history is now in `httparchive.crawl`:

| table | rows | logical | physical (BigQuery) | crawls |
|---|---:|---:|---:|---|
| `crawl.requests` | 323,112,215,447 | 12,586 TB | 2,915 TB | 276, 2011-06 .. 2026-11 |
| `crawl.pages` | 3,390,203,707 | 1,811 TB | 234 TB | 276, 2011-06 .. 2026-11 |
| `crawl.parsed_css` | 19,238,955,644 | 616 TB | 54 TB | 17, 2025-07 .. 2026-11 |

Everything else is small: `almanac` (14 tables, `cookies` is 1.27 B rows / 0.23 TiB, the rest is
tiny), `wappalyzer` (5 lookup tables), `blink_features.usage` (1.7 M rows), `performance`,
`scratchspace`. `latest.*` are views over `crawl`, and `sample_data.*_10k` are subsets of it, so
both are left out because they duplicate `crawl`. `fn` has routines and no tables.

The HTTP Archive GCS bucket (`gs://httparchive`) refuses `storage.objects.list` to our service
account, so BigQuery is the only route.

### Where the bytes are

Dry runs over the whole history (`date >= '2000-01-01'`, because every table has
`requirePartitionFilter`), giving logical bytes per column:

| table | column(s) | logical |
|---|---|---:|
| requests | `response_body` | **10,939 TB** |
| requests | `payload` (WPT per-request JSON) | 1,094 TB |
| requests | `request_headers`, `response_headers` | 412 TB |
| requests | every other column, `summary` included | 150 TB |
| pages | `lighthouse` | 1,078 TB |
| pages | `custom_metrics.*` (20 JSON columns) | 479 TB |
| pages | `payload` | 216 TB |
| pages | everything else (`summary`, `features`, `technologies`, ...) | 38 TB |
| parsed_css | `css` (JSON AST), `url` | 557 TB |

**`response_body` is 73% of everything.** In the 2026-11 crawl it is 207 of 237 TB of requests.

### Shape over time

- From mid-2022 there is one crawl a month: ~5.3 B requests, ~50 M pages (desktop + mobile),
  ~1.1 B parsed stylesheets. That is ~240 TB of requests, ~34 TB of pages and ~29 TB of
  parsed_css per crawl, logical. Before 2018-12 there were two crawls a month at 0.5-1 M pages.
- **Bodies have gaps.** Requests logical bytes per crawl drop from ~23-41 TB to 4.7 TB for
  2020-12 .. 2021-05 and to 11.8 TB for 2022-05 while the row counts do not change, so those
  crawls have few or no bodies. Before 2016 there are effectively no bodies. That needs to be in
  the README, not discovered by a user.
- **`parsed_css` is a rolling window.** The table has a partition expiration of 548 days
  (`expirationMs = 47347200000`), so BigQuery keeps only the last 18 months. Our copy would be
  the only accumulating one: load what is there, append monthly, never delete.

## Structure

One dataset, `httparchive`, three main tables plus the small ones.

- `httparchive_pages`, `httparchive_requests`, `httparchive_parsed_css`.
  `PARTITION BY toYYYYMM(date)`, one partition per crawl (the 2011-2018 half-month crawls share
  one; fine). Load one crawl per unit through a staging table and `REPLACE PARTITION`, per
  [crux](../crux/lib.sh): a single crawl of requests is hours of insert, far past the point where
  `drop_parts_of`-style retries lose the race with merges.
- `client` as `Enum8('desktop' = 1, 'mobile' = 2)`, `type` as `LowCardinality(String)`.
- **ORDER BY.** `pages`: `(client, page, date)` would be ideal for per-site history, but monthly
  partitions break cross-crawl adjacency anyway, so `(client, is_root_page, page)` within a crawl.
  `requests`: `(client, type, url, page)`, which puts every copy of the same third-party resource
  next to each other. That is what makes headers, payloads and especially bodies compress: one
  Google Analytics script is fetched by millions of pages in the same crawl.
- **JSON as `String`**, not the `JSON` type: `payload`, `lighthouse`, `custom_metrics.*`,
  `parsed_css.css` have thousands of distinct paths and would explode into subcolumns.
  `summary` has a fixed, flat key set and is the exception worth flattening into typed columns at
  load time, since it is what most HTTP Archive queries read (`bytesTotal`, `reqTotal`, ...).
  `custom_metrics` becomes 20 `String` columns, `custom_metrics_<name>`.
- Headers as `Array(Tuple(name LowCardinality(String), value String))` - names repeat (several
  `Set-Cookie`), so not `Map`. `features` and `technologies` as `Array(Tuple(...))`.
- Small tables (`almanac_*`, `wappalyzer_*`, `blink_features_usage`) are one full reload each,
  monthly.
- **If bodies are included**, not as a column of `requests` but as `httparchive_bodies`
  `(body_hash UInt128, body String)`, ReplacingMergeTree ordered by hash, with `requests`
  carrying `body_hash`. Popular scripts and stylesheets recur across millions of pages and every
  month; a content-addressed table stores each once. The dedup rate is not measured and is the
  number that decides whether bodies are feasible at all (see below).

## Size in ClickHouse (estimated)

No ClickHouse compression was measured on this data (see *Not measured*). Estimates from
comparable columns already loaded: `minicrawl.converted_content` (HTML) compresses 8.2x,
`cpp.content` 5.5x, JSON-shaped columns 10-20x; BigQuery's own Capacitor ratios here are 4.3x
(requests), 7.7x (pages), 11.5x (parsed_css), and ZSTD on sorted data usually beats them.

| scope | logical | ClickHouse, estimated |
|---|---:|---:|
| pages, all columns | 1,811 TB | 120-230 TB |
| parsed_css | 616 TB | 30-55 TB |
| requests without `response_body` | 1,656 TB | 110-250 TB |
| **everything except bodies** | **4,083 TB** | **~260-530 TB** |
| `response_body` as a column | 10,939 TB | 1.4-2.2 PB |
| `response_body` content-addressed | 10,939 TB | unknown; depends on dedup |

For scale, the whole collection today is **205.6 TiB** compressed. Without bodies HTTP Archive
would be 1.5-3x the entire collection; with bodies stored naively, 7-12x.

## Time

The link is 12.4 Gbit/s, about 1.55 GB/s. The Storage Read API sends Arrow; whether ClickHouse
asks for LZ4 buffer compression is not known, so wire bytes are assumed equal to logical bytes.
crux, the nearest precedent, sustained ~365 MB/s inbound at a memory ceiling, sharing the writer.

| scope | logical | at line rate | at 1 GB/s | at 500 MB/s |
|---|---:|---:|---:|---:|
| everything except bodies | 4.08 PB | 30 days | 47 days | 95 days |
| ... and without `lighthouse` | 3.0 PB | 22 days | 35 days | 70 days |
| everything | 15.0 PB | 112 days | 174 days | 350 days |

Each new crawl afterwards (2026-11 as the example): 28 TB of requests without bodies, 33 TB of
pages and 28 TB of parsed_css, ~90 TB logical (~17 h at line rate, ~1 day at 1 GB/s); ~300 TB with
bodies.

## Cost

- Storage Read API: $1.10 per TiB read, logical bytes of the selected columns. Everything
  except bodies is ~3,700 TiB, **~$4,100**; everything is ~13,650 TiB, **~$15,000**. Community
  sources mention a 300 TiB/month free allowance; unverified.
- **Network egress is the open question and probably the dominant one.** The writer is on AWS,
  so every byte leaves Google Cloud over the internet. Google's pricing page does not state a
  Storage Read API egress SKU in anything I could fetch; if standard internet egress applies at
  PB-tier rates (a few cents per GiB), 4 PB is on the order of **$150-300k** and 15 PB of the
  order of a million. The crux comment says egress is billed to the service account's project
  and was approved there, but crux is ~4.5 TB, a thousand times smaller. **Get the actual SKU
  from the billing export of the crux/deps_dev reads before starting anything.**

## Prerequisites

1. **The writer cannot use the fast path yet.** It runs 26.12.1.1286, which has no
   `bigquery_use_storage_read_api` (ClickHouse#137565, merged 2026-12-05). Through
   `tabledata.list` this is impossible: CrUX ran at 23 rows/s. An upgrade to a master build past
   that merge is needed, and it unblocks crux, rum_archive, deps_dev, npm, go and pypi too
   (commit 42da541 is waiting on the same thing).
2. Egress cost confirmed, as above.
3. Licence: not checked in this assessment. HTTP Archive data is believed to be openly licensed;
   confirm the exact terms on the current site before the README cites them.

## Recommendation

Load **everything except `response_body`**, all 276 crawls, newest first, one crawl per unit,
three at a time, plus the small tables; then a monthly cron for the new crawl. About 1.5-3
months of loading and ~260-530 TB, once the writer is upgraded and the egress cost is known.

Decide on bodies separately, after measuring their dedup rate on one recent crawl with the
content-addressed layout. If unique bodies are a small fraction (plausible: libraries and
frameworks dominate), they become a second phase; if not, 11 PB is out of reach for this
machine and this budget.

## Not measured

- **ClickHouse compression and read rate on this data.** A test needs a master build with the
  Storage Read API; running a downloaded build was not done in this session. First thing to
  measure: one crawl's `pages` (34 TB logical is too much for a test - restrict to
  `client = 'desktop' AND rank <= 1000`, which the clustering prunes), giving the compression
  ratio, rows/s, and the wire bytes from `NetworkReceiveBytes`.
- The body dedup rate.
- The egress SKU and rate.
