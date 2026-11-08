# Cisco Umbrella Popularity List — the top million queried domains, daily since 2017

The daily list of the top one million most queried domains as seen by Cisco Umbrella (OpenDNS) resolvers,
every day since January 2017: about 3 billion (date, rank, domain) rows. Unlike web-traffic rankings it
reflects DNS queries, so it includes CDNs, APIs, telemetry and other infrastructure domains.

- Source: http://s3-us-west-1.amazonaws.com/umbrella-static/index.html (`top-1m-<date>.csv.zip`); backfill from
  https://clickhouse-public-datasets.s3.amazonaws.com/cisco-umbrella/original/
- Raw lists mirrored as Parquet at `raw/cisco_umbrella/`
- Updates: daily

## Tables

| Table | Rows | Description |
|---|---|---|
| `cisco_umbrella` | 3 B | (date, rank, domain); rows with rank 0 mark days without a published list |

## Example queries

See [`queries/`](queries/).
