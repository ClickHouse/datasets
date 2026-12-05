# Task: make `bigquery()` fast by reading through the Storage Read API

An implementation task, following on from
[bigquery-table-function-throughput.md](bigquery-table-function-throughput.md), which measured the
problem and named the fix. This one is about how to build it, with the API exercised first-hand
rather than read about.

Everything below was measured on 2026-12-04 from the datasets writer (32 cores, 12.4 Gbit/s)
against `bigquery-public-data.deps_dev_v1`, using the Python client
(`google-cloud-bigquery-storage 2.44.0`, Arrow format) so that the numbers come from the same
machine and network as the `bigquery()` figures in the earlier document.

## The headline

| path | rows/s | note |
|---|---:|---|
| `bigquery()` — `tabledata.list`, wide table | 23 | measured earlier, CrUX |
| `bq query --format=csv` — REST query API | 6,906 | `Projects`, 5 columns |
| **Storage Read API, one stream** | **1,528,171** | `Projects`, 2 columns, no filter |
| Storage Read API, one stream, filtered | 434,109 | 4 columns + `row_restriction` |

**221x on a like-for-like single stream**, before any parallelism. The API hands out several
streams per session and they are independent, so a reader with `max_threads` cursors should do
considerably better again. For the import this document came out of, the difference is 62 days
against a few hours.

The cost is lower too: the Storage Read API bills at **$1.10/TB** against **$6.25/TB** for
on-demand query. Reading is both faster and about a sixth of the price.

## The API, in the shape ClickHouse needs

Two calls. `CreateReadSession` describes what to read and returns N stream names; `ReadRows`
streams Arrow record batches from one of them.

```python
session = client.create_read_session(
    parent="projects/<billing project>",
    read_session=types.ReadSession(
        table="projects/<project>/datasets/<dataset>/tables/<table>",
        data_format=types.DataFormat.ARROW,
        read_options=types.ReadSession.TableReadOptions(
            selected_fields=["Type", "Name", "StarsCount"],   # projection pushdown
            row_restriction="SnapshotAt >= TIMESTAMP '2026-11-30'"),  # filter pushdown
    ),
    max_stream_count=16)

for page in client.read_rows(session.streams[0].name).rows().pages:
    batch = page.to_arrow()        # a real Arrow RecordBatch
```

Each piece maps onto something ClickHouse already has:

| Storage Read API | ClickHouse |
|---|---|
| `max_stream_count`, N independent streams | `max_threads`; one pipeline source per stream |
| `selected_fields` | the columns the query actually reads |
| `row_restriction` | the part of `WHERE` that pushes down |
| Arrow `RecordBatch` | the existing Arrow input format, straight to native blocks |
| `estimated_total_bytes_scanned` | a cost/row estimate before reading |

The nested-data problem that makes CrUX 23 rows/s disappears here: Arrow carries `REPEATED RECORD`
natively as list-of-struct, so a histogram column arrives as an Arrow list rather than twelve
thousand JSON objects to parse per row. The existing Arrow reader already knows how to turn that
into `Array(Tuple(...))` / `Nested`.

## Suggested shape of the work

1. **Read path first, behind a setting.** Add the Storage Read API as an alternative source for
   `bigquery()` — `use_storage_read_api`, defaulting off at first — keeping `tabledata.list` for
   the cases it still covers. Single stream to begin with: that alone is the 221x.
2. **Then parallel streams.** Ask for `max_threads` streams and read them concurrently. They are
   independent by design, which is the thing `tabledata.list` structurally cannot do, so this is
   where the remaining factor lives.
3. **Then pushdown.** Wire the read column list into `selected_fields` and the pushable
   conjuncts of `WHERE` into `row_restriction`. Measured here: restricting one snapshot took
   `estimated_total_bytes_scanned` from 30,033 MB to 511 MB, so this is partition and cluster
   pruning, not a post-filter.
4. **Expose the estimate.** `estimated_total_bytes_scanned` is available before a single row is
   read and is what a user needs to know what a query will cost them.

`tabledata.list` is still the right path for very small reads — a read session has setup latency
that a few-row lookup should not pay — and for anything the Storage Read API does not cover.

## Things that will bite the implementation

Each of these cost time here, and none of them is in the obvious documentation path.

- **It needs a separate IAM permission.** `bigquery.readsessions.create`, via
  `roles/bigquery.readSessionUser`. A service account that queries BigQuery perfectly well today
  gets `403 the user does not have 'bigquery.readsessions.create' permission` and nothing else.
  Credentials that work with `bigquery()` now will **not** necessarily work with this path, so the
  error needs to say so and name the role, or every user will file the same ticket.
- **`parent` is the billing project, not the data's project.** The session is created under the
  caller's project and billed there, while `table=` names the public project. Getting this wrong
  gives the same opaque 403.
- **A restriction that matches nothing returns an empty stream, not an error.** `Snapshots.Time`
  displays as `2026-11-30 21:00:59`; the stored value is `2026-11-30 21:00:59.457086+00`. An
  equality built from the displayed value silently read zero rows through several rounds of
  debugging while `estimated_total_bytes_scanned` still showed a plausible 225 MB — the estimate
  describes what is scanned, not what matches. Prefer half-open ranges over equality on
  timestamps, and consider warning when a session returns no rows but scanned bytes.
- **Stream count is the server's decision.** `max_stream_count` is an upper bound: 11 streams were
  offered for a 511 MB selection and 8 for the 30 GB table. Do not assume the number asked for,
  and do not assume it scales with data size in the direction you expect.
- **Reserved words.** `row_restriction` is parsed as SQL, so a column named `From` or `To` — both
  exist in `deps_dev_v1.DependencyGraphEdges` — must be backticked there, even though
  `selected_fields` takes them as plain names.

## What is not yet measured

- **Aggregate throughput across parallel streams.** Only single-stream numbers are above. The
  per-stream figure was taken on a table whose streams each hold ~500k rows, so it includes
  session setup; a long stream will look better, and N streams may or may not scale linearly
  against a 12.4 Gbit/s link.
- **The CrUX case specifically.** The 23 rows/s number came from CrUX's histogram columns, and the
  claim that Arrow removes that cost is reasoning from the format, not a measurement. Worth
  repeating the original benchmark through this path before quoting a figure.
- **Avro versus Arrow.** Only Arrow was tried, on the grounds that ClickHouse already reads it.

---

## Measured after the merge, 2026-12-05

[ClickHouse#137565](https://github.com/ClickHouse/ClickHouse/pull/137565) landed this on
2026-12-05 behind `bigquery_use_storage_read_api`. Re-measured on the same machine with the
master build 26.12.1.1801, `clickhouse local`, `max_threads = 16`, against
`bigquery-public-data.deps_dev_v1`:

| query | path | wall | rows/s |
|---|---|---:|---:|
| `Projects`, 3 columns, `LIMIT 200000` | `tabledata.list` | 11.99 s | 16,700 |
| the same | Storage Read API | 2.54 s | 78,700 |
| `Projects`, one snapshot, 5,477,639 rows | Storage Read API, pushdown on | **2.62 s** | **2.09 M** |
| the same | Storage Read API, pushdown off | 53.87 s | - |
| `Dependencies`, the CARGO shard, 46,701,016 rows | Storage Read API, pushdown on | **5.03 s** | **9.28 M** |

Identical answers: `Snapshots` read whole through both paths gives the same 238 rows, the same
checksum and the same microsecond bounds, and the two pushdown settings above return the same
checksum over 5.5 million rows.

The profile events are there and are useful: the CARGO shard reports 1 session, **15 streams of
the 16 asked for**, and 732,768,270 bytes estimated to scan - the pushdown turning a 763 GB
partition into 733 MB, which at $1.10/TB is $0.0008.

For comparison, the hand-written Python reader this repo used in the meantime manages 1.53 M
rows/s on one stream; the server does 9.28 M with sixteen. **A loader can now be
`INSERT INTO ... SELECT FROM bigquery(...)` with no Python and no Arrow plumbing.**

### Two things to know before using it on a public dataset

Both cost time here, and the second looks like a contradiction in the error messages.

- **The fallback for the session's project reads `project_id` out of the service-account key**,
  and gcloud's `legacy_credentials/.../adc.json` does not have that field, so the session was
  created in the table's project (`bigquery-public-data`) and refused. The key written by
  `lib/bigquery-credentials.sh` does have it.
- **`billing_project` fixes the session's project and breaks the REST metadata call.** It is also
  sent as `userProject` on the `tabledata.list`-side request that fetches the schema, and that
  needs `serviceusage.services.use` on the billing project - a different permission from
  `bigquery.readsessions.create`. So an account granted exactly what the (otherwise excellent)
  access-denied message asks for still fails, with `USER_PROJECT_DENIED` from the other API.
  Worked around here by putting the billing project into a local copy of the key as `project_id`
  and leaving `billing_project` unset.
