# JSONBench — one billion Bluesky events, the JSON analytics benchmark

One billion Bluesky events, as published by ClickHouse for
[JSONBench](https://github.com/ClickHouse/JSONBench), the benchmark for JSON analytics. It is a
contiguous slice of the AT Protocol firehose — posts, likes, reposts, follows, blocks, profile and
identity events — captured with [Jetstream](https://github.com/bluesky-social/jetstream) at the moment
the network was growing fastest.

The point of having it here is that it is a *large, real, deeply nested* JSON corpus with a published
benchmark attached, so a query you write against it has numbers to be compared with.

- Source: `https://clickhouse-public-datasets.s3.amazonaws.com/bluesky/file_0001.json.gz` … `file_1000.json.gz`
- Coverage: 2024-11-21 16:25 UTC to 2024-12-04, 1 M events per file
- Updates: none (static)
- The data is public under the AT Protocol; posts may since have been deleted by their authors

For the live, continuing firehose see [`bluesky`](../bluesky/), which stores the same Jetstream events
without a fixed schema. This dataset is the frozen benchmark slice.

## Tables

| Table | Rows | Description |
|---|---|---|
| `jsonbench` | 1,000 M | `data`, one Jetstream event as `JSON`: `data.did`, `data.kind`, `data.time_us`, and for commits `data.commit.collection` / `.operation` / `.record` |

## The schema is JSONBench's

The `JSON` type declaration and the sort order are copied from
[`clickhouse/ddl.sql`](https://github.com/ClickHouse/JSONBench/blob/main/clickhouse/ddl.sql) so that
measurements against this table are comparable with the published results: the same five typed hints,
the same `max_dynamic_paths = 0`, the same `ORDER BY`. Two deliberate departures:

- **`CODEC(ZSTD(1))` is dropped**, so the collection's server-wide ZSTD(6) applies like every other
  table here. That trades a little decompression speed for about half the bytes over the wire, which
  is the right trade for data read from object storage across an ocean — but it does mean storage
  figures here are not JSONBench's.
- **The experimental `object_serialization_version` settings are omitted.** They are listed upstream as
  "planned to be default soon"; pinning them would put a non-default on-disk format in table metadata
  that an older reader might refuse to attach.

Reproducing the benchmark exactly means using JSONBench's own DDL against its own bucket. This table is
the same data, laid out the same way, published so it can be queried without downloading 130 GB first.

## Loading it

```bash
./jsonbench/populate/run.sh                 # all 1000 files
JSONBENCH_FILES=100 ./jsonbench/populate/run.sh   # the 100 M variant
```

Each batch is a single server-side `INSERT ... SELECT FROM s3(...)` over a `{0001..0025}` range, so
ClickHouse does the fetching and the data never lands on local disk.

About one line per million in the published files is truncated mid-object — a collection artefact, not
a download problem. The loader reads the files a line at a time and drops the invalid ones rather than
using the native `JSONAsObject` reader, because that reader cannot resynchronise after a truncated
record: on a 15-line sample containing one bad record, `input_format_allow_errors_ratio` kept 2 lines
of 15, while filtering on `isValidJSON` keeps the right 14. It costs about 3.5× the wall clock, all of
it in the cast and none in the validation, which is worth paying once for a static dataset. A complete
load is 999,999,241 events — 759 short of the nominal billion, which is the truncated lines. The number of files loaded is
recorded after every batch, so an interrupted run resumes at the batch boundary. `JSONBENCH_FILES`
takes the first N files, which is exactly how the benchmark defines its 1 M / 10 M / 100 M variants —
the files are in time order.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table jsonbench`.

## Example queries

[`queries/`](queries/) are the five JSONBench queries verbatim.
