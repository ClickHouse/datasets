# AMPLab Big Data Benchmark — synthetic web analytics at three scales, Berkeley 2014

The [AMPLab Big Data Benchmark](https://amplab.cs.berkeley.edu/benchmark/) (UC Berkeley, 2014): synthetic
web analytics data modelled after the Pavlo et al. benchmark, at three scales ("tiny", "1node", "5nodes"),
with three query types: scan, aggregation and join.

- Source: `s3://big-data-benchmark/pavlo/text-deflate/`
- Raw files mirrored at `raw/amplab/`
- Updates: none

## Tables

| Table | Rows | Description |
|---|---|---|
| `amplab_rankings_{tiny,1node,5nodes}` | 1.2 k / 18 M / 90 M | Page URL, page rank, average duration |
| `amplab_uservisits_{tiny,1node,5nodes}` | 10 k / 155 M / 752 M | Visits: source IP, URL, date, revenue, user agent, ... |

## Example queries

The three benchmark queries are in [`queries/`](queries/).
