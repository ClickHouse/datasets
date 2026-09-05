# OnTime: US airline on-time performance

Every scheduled domestic passenger flight in the United States since October 1987, as reported by the
airlines to the Bureau of Transportation Statistics: departure and arrival delays and their causes,
cancellations, diversions, taxi times, distances. Over 200 million flights.

- Source: https://www.transtats.bts.gov/ (Reporting Carrier On-Time Performance, monthly zip files);
  1987-2022 from the snapshot at https://clickhouse-public-datasets.s3.amazonaws.com/ontime/csv_by_year/
- Raw monthly zips mirrored at `raw/ontime/`
- Updates: daily check; BTS publishes each month with a 2-3 month delay
- Query set by Vadim Tkachenko: https://www.percona.com/blog/2009/10/02/analyzing-air-traffic-performance-with-infobright-and-monetdb/

## Tables

| Table | Rows | Description |
|---|---|---|
| `ontime` | 210 M+ | One row per flight, 109 columns |

## Example queries

See [`queries/`](queries/): the classic benchmark queries Q1-Q10 and a look at the pandemic.
