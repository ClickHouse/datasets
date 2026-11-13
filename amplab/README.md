# AMPLab Big Data Benchmark — synthetic web analytics at three scales, Berkeley 2014

The [AMPLab Big Data Benchmark](https://amplab.cs.berkeley.edu/benchmark/) (UC Berkeley, 2014): synthetic
web analytics data modelled after the Pavlo et al. benchmark, at three scales ("tiny", "1node", "5nodes"),
with three query types: scan, aggregation and join.

- Source: `s3://big-data-benchmark/pavlo/text-deflate/`
- Raw files mirrored at `raw/amplab/`
- Updates: none


## The source bucket is closed, and there is no copy of it anywhere

`s3://big-data-benchmark` returns **403 to everything** — signed, unsigned, and with
`--request-payer requester` — on `ListObjectsV2`, on `HeadObject`, and on every object key the
loader knows, over both the virtual-hosted and path-style endpoints. Checked 2026-11-13 from
an account with valid credentials in the bucket's own region. The bucket still exists (S3
answers with `x-amz-bucket-region: us-east-1`) but its policy no longer admits anybody outside
its owner. **AWS credentials do not fix it**; that was the obvious theory and it is wrong.

The project around it is gone too. `https://amplab.cs.berkeley.edu/benchmark/` now returns
**404**, and its certificate no longer validates; the page survives only in the Wayback
Machine. `amplab/benchmark` on GitHub still has `runner/prepare_benchmark.py`, and every path
in it is an `s3n://big-data-benchmark/pavlo/...` URL into the dead bucket.

Searched for a mirror and did not find one:

| Where | Result |
|---|---|
| `clickhouse-public-datasets`, `clickhouse-datasets` | no `amplab` prefix |
| Hugging Face datasets | no match for `amplab` |
| archive.org | no item containing both the benchmark and its table names |
| ClickHouse's own [example-datasets page](https://clickhouse.com/docs/getting-started/example-datasets/amplab-benchmark) | still documents the dead bucket |
| Forks of `amplab/benchmark` | the same `s3n://` paths |

## It could be regenerated, but it would not be the same data

The Wayback copy of the benchmark page says how the data was made:

> It was generated using Intel's Hadoop benchmark tools and data sampled from the Common Crawl
> document corpus.

Intel's tools are [HiBench](https://github.com/Intel-bigdata/HiBench), which is archived but
still readable, and `autogen/src/main/java/HiBench/HiveData.java` and `HtmlCore.java` generate
exactly this schema — `rankings` and `uservisits` are the Pavlo et al. (SIGMOD 2009) tables
that HiBench's own SQL workloads use.

So a dataset of this shape is reproducible at any scale. **The published one is not.** The
generator's seed and parameters were never recorded, and the `crawl` table is a sample of
Common Crawl rather than synthetic output, so what came back would be a different corpus with
the same column names. For a benchmark whose whole purpose is comparing your numbers against
somebody else's, that is not a substitute — it is a new dataset wearing the old one's schema,
and it should be called one if it is ever added.

The loader and the schemas are kept because the benchmark is still cited and the bucket may be
reopened. Nothing here can load it today.

## Tables

| Table | Rows | Description |
|---|---|---|
| `amplab_rankings_{tiny,1node,5nodes}` | 1.2 k / 18 M / 90 M | Page URL, page rank, average duration |
| `amplab_uservisits_{tiny,1node,5nodes}` | 10 k / 155 M / 752 M | Visits: source IP, URL, date, revenue, user agent, ... |

## Example queries

The three benchmark queries are in [`queries/`](queries/).
