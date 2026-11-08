# Backblaze Drive Stats — a row a drive a day, every SMART attribute, since 2013

One row per hard drive per day, for every drive in Backblaze's data centres since 2013. What model
it is, how long it has been spinning, every SMART attribute it reports — and, on exactly one day of
its life, whether it failed.

This is the largest public record of how storage hardware actually dies. Nobody else publishes a
fleet of hundreds of thousands of drives, by serial number, every day, for thirteen years.

- Source: <https://www.backblaze.com/cloud-storage/resources/hard-drive-test-data>
- Coverage: 2013-04 onwards; 45 archives, annual to 2015 and quarterly since, ~35 GB packed
- Updates: quarterly, a few weeks after each quarter closes
- License: Backblaze ask that you cite them as the source, accept responsibility for your own use,
  and do not sell the data itself. Derivative works are explicitly allowed. This publication is
  free and credits them, which is squarely inside that.

## Tables

| Table | Rows | Description |
|---|---|---|
| `backblaze_drive_stats` | ~5 M per year, growing | one drive on one day: `model`, `serial_number`, `capacity_bytes`, `failure`, and 186 SMART columns |
| `backblaze_files` | one per archive | which quarters are loaded, how many days and rows each held |

## The failure column is the whole point

`failure` is **1 on the last day a drive was in service before it was removed for failure**, and 0
on every other day. So a drive contributes one failure and many days of exposure, and the standard
measure — the annualised failure rate — is a sum over a count:

```sql
SELECT model, sum(failure) AS failures, count() AS drive_days,
       round(365 * sum(failure) / count() * 100, 3) AS annualised_failure_pct
FROM backblaze_drive_stats GROUP BY model HAVING drive_days > 100000
ORDER BY annualised_failure_pct DESC;
```

Two cautions that the numbers cannot carry themselves. Backblaze buys whatever is cheapest per
terabyte at the time, so models are not exposed to the same conditions in the same years, and a
model with a few thousand drive-days has no meaningful rate at all. The comparisons people argue
about are usually comparisons between different years wearing the same axis label.

## A schema that changed for thirteen years

The column set has grown almost every quarter: the SMART attribute list changes, `vault_id` appears
in 2021, `datacenter` and `cluster_id` in 2023. The table holds the union — **all 197 columns
Backblaze has ever published** — and the loader reads every daily file by *column name* rather than
position. A file that lacks a column leaves it null; a file that carried one at a different offset
still lands in the right place. Reading positionally would have silently shifted every value after
an inserted column, which is the kind of error that is never noticed.

2013 files have 85 columns, today's have 197, and today's are a strict superset of every year
before — which the loader relies on and the schema records.

## Notes

- The sort key is `(model, serial_number, date)`. Model first because that is the question the
  dataset exists to answer; then serial, which puts a drive's entire life in one contiguous run;
  then date to order it. That ordering is also what makes the data compress: a drive's SMART
  counters climb by a little each day, so `Delta` turns "power-on hours went up by 24 again" into
  almost nothing. Loaded, 45.1 million drive-days occupy **836 MiB, a compression ratio of 60×**,
  and the whole thirteen years should land around 10 GB.
- The codecs here survive ClickHouse 26.10's new default of ZSTD(3) for large parts, where Gaia's
  mostly did not: measured over 20 days, 95,883,384 bytes with the default alone against 91,320,562
  with these, so they are still worth 4.8%. Delta on a slowly-climbing counter is knowledge about
  the data that no general-purpose default can have. Against the older LZ4 default they were worth
  43%, so most of that gap has now been closed by the server.
- `ReplacingMergeTree` on that key means a drive-day is unique, so re-loading an archive after an
  interrupted run collapses rather than doubling. Verified: a partial 4.5 M-row insert plus a full
  5.1 M-row reload came to exactly 5,091,501 after merging.
- `smart_N_normalized` is the drive's own health scale, where higher is better and the scale is
  vendor-specific. `smart_N_raw` is the underlying counter and is the one worth reading — but its
  units are also vendor-specific, notoriously so for SMART 194, temperature.
- `capacity_bytes` is -1 where the drive did not report one.
- The 2013 archive was zipped on a Mac and carries a `__MACOSX` resource fork beside every CSV. The
  loader excludes them; they match `*.csv` and are not CSV.

## Loading

```bash
./backblaze/populate/run.sh                    # all 45 archives, about 35 GB
BACKBLAZE_ARCHIVES=4 ./backblaze/populate/run.sh   # or just the next four
```

The `backblaze_files` ledger makes it resumable a quarter at a time: a run that is stopped, or
bounded with `BACKBLAZE_ARCHIVES`, leaves the table honest about what it holds, and the next run
picks up from there.
