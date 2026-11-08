# Tranco top sites ranking — a research-grade ranking of the million most popular websites

[Tranco](https://tranco-list.eu/) is a research-oriented ranking of the one million most popular websites,
combining several sources to resist manipulation. One list per day since February 2019: about 2.7 billion rows.

- Source: https://tranco-list.eu/ (daily lists via the API); backfill from
  https://clickhouse-public-datasets.s3.amazonaws.com/tranco/original/
- Raw lists mirrored as Parquet at `raw/tranco/`
- Updates: daily
- Citation: Le Pochat et al., "Tranco: A Research-Oriented Top Sites Ranking Hardened Against Manipulation", NDSS 2019

## Tables

| Table | Rows | Description |
|---|---|---|
| `tranco` | 2.7 B | (date, rank, domain); rows with rank 0 mark days without a published list |

## Example queries

See [`queries/`](queries/), including a comparison with the Cisco Umbrella DNS ranking.
