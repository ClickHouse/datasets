# AMPLab Big Data Benchmark — synthetic web analytics at three scales, Berkeley 2014

The [AMPLab Big Data Benchmark](https://amplab.cs.berkeley.edu/benchmark/) (UC Berkeley, 2014): synthetic
web analytics data modelled after the Pavlo et al. benchmark, at three scales ("tiny", "1node", "5nodes"),
with three query types: scan, aggregation and join.

- Source: `s3://big-data-benchmark/pavlo/text-deflate/`
- Raw files mirrored at `raw/amplab/`
- Updates: none


## The source bucket is closed

`s3://big-data-benchmark` returns **403 to everything** — signed, unsigned, and with
`--request-payer requester` — on `ListObjectsV2`, on `HeadObject`, and on every object key the
loader knows. Checked 2026-11-13 from an account with valid credentials in the bucket's own
region. The bucket still exists (S3 answers with `x-amz-bucket-region: us-east-1`) but its
policy no longer admits anybody outside its owner.

This is not a credentials problem and AWS credentials do not fix it: the 2013 Berkeley AMPLab
benchmark data appears to have been withdrawn. The loader and the schemas are kept because the
benchmark is still cited and the data may come back somewhere; nothing here can load it today.

## Tables

| Table | Rows | Description |
|---|---|---|
| `amplab_rankings_{tiny,1node,5nodes}` | 1.2 k / 18 M / 90 M | Page URL, page rank, average duration |
| `amplab_uservisits_{tiny,1node,5nodes}` | 10 k / 155 M / 752 M | Visits: source IP, URL, date, revenue, user agent, ... |

## Example queries

The three benchmark queries are in [`queries/`](queries/).
