# M-Lab — how fast the internet actually was, by country, region and AS, since 2020

How fast the internet actually was, every day since 2020, for every country, region and autonomous
system that ran enough speed tests to measure — from Measurement Lab's own published statistics.

- Source: `gs://statistics-mlab-oti` (public, anonymous), <https://www.measurementlab.net/>
- Coverage: 2020-01-01 to 2024-03-26, aggregated four ways
- Updates: weekly (a check that the pipeline has restarted, not an expectation that it has)
- License: M-Lab data is in the public domain under CC0, with attribution requested.

## Tables

| Table | Description |
|---|---|
| `mlab_daily_stats` | one bucket of one day's speed distribution, per continent, country, region or AS |
| `mlab_files` | the load ledger |

## What this is, and what it is not

M-Lab runs NDT — the speed test behind a great many "test my connection" buttons — and has kept
every result since 2009. **Those raw results are not here.** They exist in two places and neither
is loadable as things stand:

- **BigQuery** (`measurement-lab.ndt.*`), which is the route M-Lab recommends. Creating jobs is no
  longer the obstacle — `roles/bigquery.jobUser` landed on 2026-10-16, see
  [`docs/bigquery-credentials.md`](../docs/bigquery-credentials.md), and `chrome-ux-report` reads
  fine with it — but `measurement-lab:ndt.unified_downloads` still answers *"User does not have
  permission to query table"*. That grant is M-Lab's to make, not ours.
- **The public GCS archive**, as millions of small `.tgz` of gzipped JSON. One day of `ndt7` alone
  is over a thousand tarballs and ~2 GB, and the series runs back to 2009.

What *is* here is M-Lab's own daily aggregation of exactly that data, published openly and
anonymously, and it answers most of what the raw tests get asked.

## A row is a bucket of a distribution

Not a test, and not a day. There are **eight buckets**, in Mbit/s, spaced half a decade apart:
0, 1.78, 5.62, 17.8, 56.2, 178, 562, 1778, 5623. Speed distributions are log-normal and a linear
histogram of them is unreadable.

Two things follow, and both are easy to get wrong:

**`download_MED` and the quartiles are the whole day's figures**, repeated identically on all
eight bucket rows of that day. Only `*_samples_bucket` and `*_frac_bucket` vary by bucket.
Averaging `download_MED` across bucket rows averages the same number eight times; summing
`*_samples_day` counts the day eight times.

```sql
-- Right: one row per day, from any one bucket.
SELECT date, any(download_MED) AS median_mbps, any(dl_samples_day) AS tests
FROM datasets.mlab_daily_stats
WHERE scope = 'country' AND scope_id = 'US'
GROUP BY date ORDER BY date;
```

**The four scopes overlap completely.** A test in Texas is in the `asn` rows for its ISP, the
`region` rows for Texas, the `country` rows for the US and the `continent` rows for North America.
Mixing scopes in one aggregate counts every test four times.

## The pipeline stopped

The last date in the published data is **2024-03-26**. M-Lab's statistics pipeline has not emitted
anything since. The update script runs weekly and will pick it up if it restarts; it is written as
a check rather than an expectation, which is why it is weekly and not daily.

## Example queries

See [`queries/`](queries/).
