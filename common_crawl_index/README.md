# Common Crawl URL index

**License: [Common Crawl Terms of Use](https://commoncrawl.org/terms-of-use)** (last updated
2024-03-07), shipped verbatim as
[LICENSE-common-crawl-terms-of-use.txt](LICENSE-common-crawl-terms-of-use.txt). Common Crawl
publishes the data "for anyone to access ... for the purpose of enabling a new wave of innovation,
education and research" and grants "a limited, non-assignable, non-transferable,
non-sublicensable, non-exclusive, limited license to access and use the Service"; the terms place
no restriction on redistributing the index, and say that "your use of the Crawled Content signifies
your binding acceptance of the ToU". Whoever queries these tables is using Common Crawl's data and
is bound by those terms - section 2 forbids, among other things, "collecting or harvesting any
personally identifiable information or personal information for use separately from the Crawled
Content", and section 3 says the crawled material may carry third-party rights of its own. The
index is metadata about pages (URLs, status codes, MIME types, digests, WARC offsets), not the
pages' content.

Every URL capture [Common Crawl](https://commoncrawl.org) has made since 2013 - about **400
billion rows** from 127 monthly crawls - and the host- and domain-level centrality ranks of its
web graph since 2017. This is the largest dataset in the collection.

| table | what | rows | source |
|---|---|---|---|
| `common_crawl_index` | one row per fetch: URL, host, registered domain, time, HTTP status, MIME type, charset, languages, content digest, redirect target, and where the record is in the WARC files | ~400 B | [cc-index-table](https://data.commoncrawl.org/cc-index/table/cc-main/warc/), Parquet |
| `common_crawl_index_files` | ledger: one row per Parquet file loaded, with its footer row count | 99,285 | |
| `common_crawl_crawls` | every crawl with its dates, CDX endpoint, file counts and published page count | 130 | [collinfo.json](https://index.commoncrawl.org/collinfo.json), [cc-crawl-statistics](https://github.com/commoncrawl/cc-crawl-statistics) |
| `common_crawl_host_ranks` | harmonic centrality and PageRank of every host, per web graph release | ~30 B | [web graphs](https://commoncrawl.org/web-graphs) |
| `common_crawl_domain_ranks` | the same per registered domain, with its host count | ~7 B | [web graphs](https://commoncrawl.org/web-graphs) |
| `common_crawl_ranks_files` | ledger: one row per ranks file loaded | 111 | |

## What a row is

Each crawl is three subsets, kept in the `subset` column:

- `warc` - the successfully fetched pages, 1.5-3.5 billion per crawl. Their count is exactly the
  "pages" number Common Crawl publishes for the crawl (2,209,567,805 for CC-MAIN-2026-47 and
  1,796,098,643 for CC-MAIN-2013-20, both checked against the sum of every file footer), and the
  monitor holds the table to it.
- `robotstxt` - every robots.txt fetch, from CC-MAIN-2016-36.
- `crawldiagnostics` - redirects, 404s, 5xx and the other non-200 answers, from CC-MAIN-2016-36.

A row is also a pointer to the archived response:

```sql
SELECT format('curl -s -r {}-{} https://data.commoncrawl.org/{} | gzip -dc',
              warc_record_offset, warc_record_offset + warc_record_length - 1, warc_filename)
FROM common_crawl_index
WHERE url_host_registered_domain = 'clickhouse.com' AND url_surtkey = 'com,clickhouse)/'
```

returns commands that fetch the page as the crawler saw it (checked: the WARC-Record-ID in the
fetched record equals `warc_record_id` in the row).

## Sort key and how to query it

`ORDER BY (url_host_registered_domain, url_surtkey, fetch_time)`. Everything ever fetched from one
registered domain is one contiguous range, all crawls together, so "this site over thirteen years"
reads a few megabytes of a 30 TB table. Within a domain, the
[SURT](https://heritrix.readthedocs.io/en/latest/glossary.html#surt) orders by host (reversed:
`com,example,blog)/...`) and then by path, so a host or a URL prefix inside a domain is also a
range. **Always name the registered domain**: a query on `url_host_name` or `url` alone, or on
`crawl` alone, reads the whole table. `url_host_registered_domain` is the empty string for IP
addresses and hosts with no registrable domain (it is NULL in the source; the sort key cannot be
Nullable).

## Columns, and the crawls that have them

The source schema grew over the years. A column a file does not have is NULL in its rows - "not
recorded", not "empty":

| column | from |
|---|---|
| `content_charset`, `content_languages` | CC-MAIN-2018-39 |
| `fetch_redirect`, `content_truncated` | CC-MAIN-2019-47 |
| `warc_record_id` | CC-MAIN-2026-30 |

Everything else is in every crawl. The `robotstxt` and `crawldiagnostics` subsets begin with
CC-MAIN-2016-36.

### What was left out

Only columns that are functions of a column that is kept:

- `url_host_2nd_last_part` .. `url_host_5th_last_part`: `splitByChar('.', url_host_name)[-2]`
  .. `[-5]` (NULL for IP addresses, as in the source).
- `url_host_name_reversed`: `arrayStringConcat(arrayReverse(splitByChar('.', url_host_name)), '.')`.
- `warc_segment`: the directory after `/segments/` in `warc_filename`
  (`extract(warc_filename, '/segments/([^/]+)/')`).
- `crawl` and `subset` are not columns in the Parquet files at all, only directories in their
  paths; the loader writes them from the path it asked for.

Checked on files of 2013 and 2026: zero rows where the dropped column differs from its derivation.
`url_path`, `url_query` and `url_host_name` look derivable from `url` too, and are kept, because
in 2013 a few hundred rows per file differ from what ClickHouse's `path()` and `domain()` return.

Types: `fetch_time` is `DateTime` because every value in the source is a whole second (the old
files store INT96 nanoseconds, the new ones milliseconds; the loader refuses a fraction).
A few source dates are wrong, mostly in `robotstxt` (years off, stored as recorded); one that
does not fit `DateTime` at all - the year 4619 or 0019, in one or two rows of some CC-MAIN-2019-43
files - is stored as `1970-01-01 00:00:00`, not recorded.
`fetch_status` is `UInt16` (Int16 in the source; a negative one, a single -1 seen in
CC-MAIN-2021-17, is stored as 0). 0 is the source's own value for a response without a valid status code. Values under 100 are
real too: servers that answered with a malformed status line, recorded as sent - a 26 from
`m.luanchuan.cc/error.aspx?code=26` (CC-MAIN-2026-39) and a 3 from `sensfigure.com/robots.txt`
(CC-MAIN-2026-43), one row in over a million each. Filter on `fetch_status BETWEEN 100 AND 599`
for well-formed HTTP.
`warc_record_offset` and `warc_record_length` are `UInt32` (Int32 in the source; files are under
2 GB). `warc_record_id` is `UUID`: the source holds the 16 raw bytes of the record's `urn:uuid`.

## Web graph ranks

Common Crawl builds a [host- and a domain-level hyperlink graph](https://commoncrawl.org/web-graphs)
from three consecutive crawls, about every month since 2024 and every quarter before, and
publishes each node's harmonic centrality and PageRank with its rank by each. The releases go back
to February 2017 (the first was host-only). One file is not loaded: the host ranks of
cc-main-2017-aug-sep-oct, whose 5.1 billion ranks do not fit the `UInt32` rank columns. Hosts and domains
are published with their labels reversed (`com.example.www`), which is what the tables sort on;
`host` and `domain` are the same names the right way round. `common_crawl_ranks_files.last_month`
dates each release from its name - the way to find the newest.

The 2017-2019 host graphs ranked every host ever seen, linked or not: 5 billion hosts in
cc-main-2017-aug-sep-oct (79 GB of gzip), against 250 million in 2026. That is why the host table
is large.

## Size

Measured 2026-11-28:

| | files | Parquet | rows |
|---|---|---|---|
| index, 127 crawls | 99,285 | ~32 TB | ~400 B (335.7 B warc + ~62 B robotstxt and crawldiagnostics) |
| CC-MAIN-2026-47 alone | 900 | 227.5 GB | 2.70 B (2.21 B warc, 81 M robotstxt, 411 M crawldiagnostics) |
| host ranks, 56 releases | 56 | 555 GB gzip | ~30 B |
| domain ranks, 55 releases | 55 | 129 GB gzip | ~7 B |

The warc row counts are Common Crawl's published page counts; the Parquet total is every 10th
file's size measured for the 39 oldest crawls and bytes-per-page from CC-MAIN-2026-47 for the rest.
In ClickHouse a single file comes out at 85-104 bytes a row, about the size of its Parquet (ZSTD,
LowCardinality): ~30 TB for the index before the cross-crawl merges, which put the same URL's
captures next to each other and should shrink `url`, `url_surtkey` and `content_digest`.

## Loading

`populate/run.sh` (and the weekly update) runs two loads side by side, under the one dataset lock:
the ranks (one file at a time, streamed - the largest is 79 GB) and the index. Neither waits for
the other, a failure of either does not stop the other, and the run exits non-zero at the end if
either failed; a 403 to either stops both. They used to run one after the other, ranks first, and
the first writer run (2026-12-01) died in the ranks step without starting the index. The index:

1. the crawl list from collinfo.json and each crawl's file list from
   `crawl-data/<crawl>/cc-index-table.paths.gz` (the bucket cannot be listed anonymously);
2. files not in the ledger, in units of `CCI_FILES_PER_UNIT` (20) files of one crawl and subset,
   newest crawl first;
3. per unit, `CCI_JOBS` (2) at a time: each file downloaded whole with one connection, checked
   against its Parquet footer, transformed by clickhouse-local into the unit's own staging table,
   and the insert's row count held to the footer's; then the unit moves into the table between a
   `moving` and a `loaded` ledger row. A crash anywhere is settled exactly by the next run: a unit
   left at `moving` either still has its rows in its staging table (the move is repeated) or does
   not (the move happened); a staging table without a `moving` row was never complete and is
   dropped.

Twenty files a unit, not one: moving a part between tables on this disk copies every file of the
part under a lock that stops all merges on the writer, and 99,000 one-file moves would hold it for
weeks; 5,000 moves of 100-million-row units hold it for two to three days in all, spread over the
load.

**Time.** Over HTTPS the source gives one connection 4-9 MB/s (measured), so two workers move
~32 TB in **about four weeks**; inserting is about as fast (6.2 M rows in 47 s in clickhouse-local
per worker), so more workers would only help with a faster source. With AWS credentials of any
account in the environment the loader downloads from `s3://commoncrawl` instead (signed requests
are required; the machine is in us-east-1 with the bucket), and the load becomes bound by
inserting: perhaps ten days at `CCI_JOBS=4`. The ranks take about a day (684 GB at one
connection), and stream from S3 too when it is available. The writer has had an instance role
for this since 2026-12-03 (`datasets-commoncrawl-read`: read-only, any bucket outside its own
account); 115 MB of index came down in one second. The run is resumable at any point; it is heavy, and is the kind of load that belongs
in `systemd-run`.

## Source traps

- **The CDN blocks.** data.commoncrawl.org is CloudFront in front of the bucket, and it throttles
  everyone at once: 503 "Slow Down" to single requests under load, and a 403 "Request blocked" to
  every request from this machine for about four minutes - twice on 2026-11-28, once after 24
  concurrent Parquet readers and once after ~2,000 HEAD requests at 1.5 a second. Every request
  the loader makes to it - downloads, HEADs, the 64 KB header reads of the ranks files - goes
  through one function that retries a 503 with a growing pause and stops on the first 403, with the
  marker that tells every worker to stop too. (The first writer run read a ranks file's header with
  a bare curl, got a 503, and died on an "unexpected header" that was empty.) A ranks stream that
  breaks is dropped and started again, up to three times. Files are downloaded with curl, never read with `url()`: the Parquet reader
  makes many parallel range requests per file, which is what set off the first block.
- **The bucket refuses anonymous S3.** `aws s3 ls --no-sign-request` is AccessDenied and an
  unsigned GET is 403; only HTTPS through the CDN is anonymous.
- **A directory in a file list.** CC-MAIN-2026-34's `cc-index-table.paths.gz` starts with the
  line `cc-index/table/cc-main/warc/crawl=CC-MAIN-2026-34/` - a folder marker, not a file. The
  loader drops exactly that line and dies on anything else that is not a Parquet path.
- **Not every subset has 300 files**: CC-MAIN-2017-34 has 294 warc and 294 robotstxt files,
  CC-MAIN-2020-10 299 and 298. The counts come from the file lists, never from an assumption.
- **The schema grew** (see the table above), `fetch_time` changed encoding, and the pre-2015
  files are gzip-compressed Parquet (`*.gz.parquet`) where later ones are zstd. The files are read
  with an explicit structure and `input_format_parquet_allow_missing_columns`.
- **The 2017 web graph files are different**: `hc_pos` for `harmonicc_pos` in the header, no
  `n_hosts` in the domain files, ranks files at `hostgraph/ranks.txt.gz` instead of
  `host/<release>-host-ranks.txt.gz`, and one file pads its rank with spaces (`1     `). The
  files are read by position and the header checked against the two known spellings. Each
  release's files are found with a HEAD on the modern layout, and index.html is read only for the
  three releases where that is a 404: reading all 56 index pages cost the first writer run 32
  minutes of 503 back-offs, the HEADs take under four, and the result is cached for reruns.
- **The 2008-2012 crawls** (ARC format) have no columnar index; they are in
  `common_crawl_crawls` with zero files.

## Updates

Weekly (`update/run.sh`, Tuesdays): the same cycle, which loads whatever the ledgers do not have -
a new crawl's ~900 files (two to three days over HTTPS) and any new web graph release. The
populate and the update share the dataset's lock, so the update does nothing while the populate is
still running.

## Monitor

Ledger against table (each file's footer count was matched by its insert, and their sum must equal
the table's count); every file of every crawl older than five weeks loaded, against the file lists;
every complete crawl's warc rows equal to the page count Common Crawl publishes; and, on the
wikipedia.org slice the sort key makes cheap, no WARC record twice, fetch times inside their
crawl's dates, WARC files of the row's own crawl, and wikipedia.org present in every crawl. For the
ranks: ledger against table, every release at both levels, a release within five months, and
google.com ranked in every domain release.
