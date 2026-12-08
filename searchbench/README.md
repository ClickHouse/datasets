# SearchBench — fifty billion log lines, indexed for phrase search

The table behind the ClickHouse entry of [SearchBench](https://github.com/serenedb/searchbench),
a benchmark of full-text search engines on log-shaped data by SereneDB. It compares ClickHouse,
Elasticsearch, OpenSearch, CrateDB, ArangoDB and others on 92 queries: term, boolean, phrase,
prefix, fuzzy and regexp search, counted, faceted, top-K and joined across traces.

The corpus is TextBench's, the same one this collection already has as
[`textbench`](../textbench/). It is one day of synthetic OpenTelemetry output, **2025-09-23**,
from the OpenTelemetry demo shop. What is different here is the index and the schema. This is
the table exactly as SearchBench's ClickHouse adapter creates it, so the benchmark's queries
run unchanged once `otel_logs` is replaced with `searchbench`.

- Source: `s3://public-pme/text_bench/`, 50 Parquet files of a billion rows each (~41 GB apiece,
  2.05 TB in total), public and unsigned, region `eu-west-3`. SearchBench's
  [`lib/download-otel-logs`](https://github.com/serenedb/searchbench/blob/main/lib/download-otel-logs)
  reads the same files; its `otel_logs_50b` tier is all of them, and that is what is loaded here.
- License: Apache-2.0, for both the data (TextBench) and the benchmark (SearchBench). The data
  is **synthetic** — nobody's production traffic.
- Updates: static.

## Tables

| Table | Rows | Description |
|---|---|---|
| `searchbench` | 50 bn | One OpenTelemetry log record, with a phrase-capable full-text index over `Body` |
| `searchbench_files` | 50 | Import ledger — one row per Parquet part |

## How it differs from `textbench`

| | `textbench` | `searchbench` |
|---|---|---|
| Text index | tokens only | tokens **and positions** (`support_phrase_search = 1`) |
| Posting list codec | server default | **PFOR**, declared on the index |
| `matchPhrase(Body, ...)` | not answered by the index | answered by the index |
| `Timestamp` | `DateTime64(9)`, plus `TimestampTime` | `DateTime` (seconds), as in the benchmark |

The index is declared as

```sql
INDEX text_idx(Body) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lower(Body),
                               support_phrase_search = 1, posting_list_codec = 'pfor')
```

PFOR is already the default posting-list codec in ClickHouse 26.12. It is still written out on
the index, because a default can change between releases and an explicit argument cannot. On
the first five million rows of `part_000`:

| Index | Size |
|---|---|
| tokens, no codec | 49.2 MiB |
| tokens, PFOR | 41.2 MiB |
| tokens + positions, no codec | 73.7 MiB |
| tokens + positions, PFOR | **65.7 MiB** |

That is 36.2 MiB of compressed columns either way. Positions cost about 60% more index; PFOR
saves 11–16% of it.

## Querying it

Use the token functions against the **raw** column. The preprocessor lowercases both the stored
tokens and the search terms, so writing `lower(Body)` yourself hides the column from the index:

```sql
SELECT count() FROM datasets.searchbench WHERE hasToken(Body, 'timeout');
SELECT count() FROM datasets.searchbench WHERE hasAllTokens(Body, ['failed', 'order']);
SELECT count() FROM datasets.searchbench WHERE matchPhrase(Body, 'failed to place order');
```

Of the 92 SearchBench queries, 70 have a ClickHouse form. The other 22 are marked UNSUPPORTED
in the benchmark: BM25-ranked top-K and proximity search, which this index does not do. Its fuzzy,
prefix and regexp queries do run. They filter with `position(lower(Body), ...)` and then check
`tokens(...)`, so they scan the bodies rather than use the index. The full ClickHouse query set
is [`clickhouse/queries.sql`](https://github.com/serenedb/searchbench/blob/main/clickhouse/queries.sql).

## Sort key

`ORDER BY (ServiceName, Timestamp)`, the benchmark's own. A query that pins a service and a time
range prunes to a few granules; a query that only searches text leans entirely on the index. The
column names are OpenTelemetry's CamelCase for the same reason: the benchmark's queries use them.

## Example queries

See [`queries/`](queries/).
