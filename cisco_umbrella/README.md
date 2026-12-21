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

## Reading the rank as usage

The list has ranks, not counts. The inverse of the rank, `1e9 / rank`, approximates the relative usage of a
domain, because popularity follows Zipf's law.

**Use it for trend analysis rather than for comparison.** A host against its own past is informative. Two different
hosts are not directly comparable: services differ in how often their clients look up a name, how many hosts they
spread over, and how many of their customers use Cisco's resolvers. Keep in mind:

- The rank is reported to reflect the number of unique client addresses that look a domain up, rather than the
  number of requests, and only among the users of Cisco's resolvers, many of which are companies.
- A domain includes its subdomains, so a host and its parent should not be added up.
- A domain outside the top million has no row, which means a usage below 1000 on this scale.
- The composition of the list changed around March 2026, and many hosts step up or down at that point.

## Example queries

See [`queries/`](queries/).
