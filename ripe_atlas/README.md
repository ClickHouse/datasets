# RIPE Atlas — the largest active measurement network, some 13,000 probes

The largest active measurement network on the internet — ~13,000 probes in homes, offices and
datacentres — as far as it is published in bulk: the probe inventory since 2014, the measurement
catalogue since 2015, the anchor mesh since 2025, and every probe connect and disconnect.

- Source: <https://ftp.ripe.net/ripe/atlas/> and
  <https://data-store.ripe.net/datasets/atlas-daily-dumps/>
- Coverage: probes 2014-03 →, measurements 2015 →, anchors 2025 →, connections ~30 days rolling
- Updates: daily
- License: RIPE NCC publishes Atlas data openly under its
  [terms](https://atlas.ripe.net/legal/terms-conditions/).

## Tables

| Table | Description |
|---|---|
| `atlas_probes` | the vantage points: where each probe is, its AS and prefix, its uptime |
| `atlas_measurements` | the catalogue of public measurements — what was measured, by whom, how often |
| `atlas_anchors` | the always-on anchors that also act as targets |
| `atlas_anchor_measurements` | which measurement points at which anchor |
| `atlas_connections` | every probe connect and disconnect |
| `atlas_files` | the load ledger |

## The measurement results are not here, and will not be

This is the one place in this collection where the obvious table is missing on purpose.

Atlas results are **not published in bulk**. The FTP archive carries measurement *metadata*; the
daily dumps carry connection events; the only route to an actual ping or traceroute result is the
REST API. Measured from this machine, that API served **5 MB in 60 seconds** — about 83 KB/s. The
built-in measurements alone produce on the order of a hundred million results a day, so
backfilling them would be years of continuous requests against a free community service that
explicitly asks people not to do that.

So this dataset is the **catalogue and the vantage points**, which is what tells you which results
to ask for. Fetching those is one request:

```sh
curl 'https://atlas.ripe.net/api/v2/measurements/1001/results/?start=1788220800&stop=1788221100&format=json'
```

```sql
-- Find the measurement first: every continuous public traceroute against a root server.
SELECT msm_id, dst_name, af, interval_seconds, participant_count
FROM datasets.atlas_measurements
WHERE snapshot_date = (SELECT max(snapshot_date) FROM datasets.atlas_measurements)
  AND type = 'traceroute' AND status_name = 'Ongoing' AND dst_name LIKE '%root-servers.net'
ORDER BY participant_count DESC;
```

## Connections are the one table with a clock on it

RIPE keeps about thirty days of connection dumps. Everything else here can be caught up from the
FTP archive at any time; **this cannot** — an hour not captured before it ages out is gone. The
loader therefore does connections before anything else, and the monitor treats staleness in that
table as a real alarm rather than a nag.

It is also the most immediately useful of the four. A disconnect is a probe losing its path to
RIPE's controllers, and a lot of disconnects sharing an ASN and a minute is an outage:

```sql
SELECT toStartOfMinute(timestamp) AS minute, asn, count() AS probes_lost
FROM datasets.atlas_connections
WHERE event = 'disconnect' AND asn IS NOT NULL
GROUP BY minute, asn HAVING probes_lost >= 10
ORDER BY probes_lost DESC LIMIT 25;
```

## Two things the source does that will mislead you

**Anchor coordinates are in radians.** The Parquet files store `lat = 0.4368` for Dubai. They are
converted to degrees on load, and the monitor asserts the conversion still happens — without it
every anchor lands within a degree and a half of Null Island and looks perfectly plausible.

**The measurement dumps changed shape twice.** From RIPE's own README: before 2025-02-18 a daily
dump held the measurements active in the past *two* weeks rather than one; up to 2020-11-11 the
dumps were weekly and held *every* public measurement rather than the active set; and until
2015-08-17 the stop time was filled in with the start time. Any analysis of measurement lifetimes
that crosses those dates is reading changes in the dump format as changes in the world.

A probe's `address_v4` is null unless its host chose to make the probe public — `is_public` says
which, and the null is a choice rather than a gap.

## Example queries

See [`queries/`](queries/).
