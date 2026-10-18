# WSPR — eighteen years of measured radio propagation

Every radio path the Weak Signal Propagation Reporter network has measured since March 2008:
**11,355,243,459** of them, from 3.88 million distinct transmitting callsigns, each one a
transmitter heard by a receiver at a known instant, with both ends located and the
signal-to-noise ratio recorded.

- Source: the monthly archive at <https://www.wsprnet.org/archive/> — 219 files, 195 GB compressed
- Coverage: **2008-03-11 22:02 UTC to 2026-05-01 03:00 UTC**, and then it stops; see *The archive
  has stopped* below
- Updates: checked daily, in the hope that it restarts
- License: **not stated anywhere we can read.** See *Licensing* below — this one is unresolved.

## Tables

| Table | Rows | Description |
|---|---|---|
| `wspr_spots` | **11,355,243,459** | one report: this transmitter was heard by that receiver, then, at that SNR |
| `wspr_files` | 219 | the load ledger, one row per monthly file, with its size and row count |

83.24 GiB on disk at 7.87 bytes a row, from 194.41 GiB of compressed source. The spot ids run to
12,309,645,039, so about 950 million ids in the sequence were never published or were withdrawn —
the count is the count, not the last id.

## Why this dataset is unusual

Almost everything published about radio propagation is a *model*: VOACAP, ITU-R P.533, a prediction
of what a band should do given a sunspot number. WSPR is the opposite. A station transmits its
callsign, grid square and power in a two-minute slot at a few milliwatts to a few watts; every
receiver on that band that decodes it uploads a report. Nobody is trying to make a contact and
nobody is choosing which paths to measure — the network simply records what the ionosphere did,
from both ends, every two minutes, on nineteen bands, through two solar cycles.

The first row in the archive is Joe Taylor — K1JT, who wrote WSPR, Nobel laureate for the discovery
of the binary pulsar — heard on 30 m by WD4KPD at 22:02 UTC on 11 March 2008, 575 km away at −21 dB.

```sql
-- Two solar cycles on 20 m, as the median path length people actually achieved.
SELECT toStartOfMonth(time) AS month, count() AS spots, round(median(distance_km)) AS median_km
FROM datasets.wspr_spots WHERE band = 14 GROUP BY month ORDER BY month;
```

More in [`queries/`](queries/): the band over the solar cycle, one station's whole history, the grey
line measured rather than modelled, and the Maidenhead-locator conversion.

## The archive has stopped

The newest file, `wsprspots-2026-05.csv.gz`, holds **three hours** of data — 2026-05-01 00:00 to
02:59 — and carries a modification time of 2026-05-24. Every month after it returns 404.

The data did not stop. WSPR reports are still arriving; a live mirror of the same spots at
`db1.wspr.live` is about half a billion rows ahead of this archive. What stopped is the
volunteer-run job that cuts the monthly files, some time on 1 May 2026.

So this dataset is complete up to 2026-05-01 and then it ends, and it says so rather than
pretending otherwise. The update script runs daily anyway, because when the archive restarts there
will be months of backlog and nobody will announce it. The monitor deliberately does **not** check
freshness — it checks that the ledger has no holes, which is the thing that would actually be our
fault.

## Licensing

**WSPRnet publishes no licence that can be read without an account.** The archive directory is
served openly and anonymously, the data is volunteer-contributed, and third parties have
republished it for years — `wspr.live`, `wspr.rocks` and several map sites, all linked from
WSPRnet's own front page. But `wsprnet.org/drupal/` returns 403 to an anonymous request and the
terms pages are behind a login, so "everybody does it" is the only evidence there is, and that is
not a licence.

The one place that does serve these spots as SQL, `db1.wspr.live`, states: *"You are allowed to use
the services provided on wspr.live for your own research and projects, as long as the results are
accessible free of charge for everyone. You are **not allowed to use this service for any
commercial or profit oriented use cases**."* That restricts their service rather than WSPRnet's
data, which is why this loader reads the archive files and not wspr.live — but it is a signal about
how the community expects this data to be used.

## The data is as reported, which is not the same as correct

WSPRnet does no validation. A receiver with a wrong clock, a mistyped grid square, a decode of
noise, and a station reporting a frequency that does not exist all appear here exactly as they
arrived:

- In 2015-06 alone, 67 rows claim a frequency of 10000.000000 MHz and carry a `band` of 32767 —
  Int16 saturation, *in the source*. The monitor tolerates a fraction of these rather than pretending
  they are not there.
- `power_dbm` is what the operator typed into their software, not a measurement. 60 dBm is a
  kilowatt, which is not a WSPR power level, and it occurs.
- `distance_km` and `azimuth` are computed by WSPRnet from the two grid squares, so they inherit
  every wrong grid square.
- Nine rows of February 2026 report a **negative** frequency, between −1.5 and −2.0 MHz, and all
  nine are on band −1 — the 2200 m allocation at 137 kHz. Somebody's software subtracted a dial
  frequency the wrong way round. `frequency_hz` is `Int64` so that they arrive as written; the
  first version of the loader used `UInt64` and the conversion aborted a 3.2 GB insert 185 million
  rows in.

Filter before you conclude. `snr_db BETWEEN -34 AND 10` and a sanity bound on `distance_km` removes
nearly all of it.

## Coordinates are not stored

`tx_grid` and `rx_grid` are [Maidenhead locators](https://en.wikipedia.org/wiki/Maidenhead_Locator_System),
four or six characters. The centre of a locator square is an exact function of the string, so
storing latitude and longitude as well would be four more `Float32` columns on twelve billion rows
to hold something a `WITH` clause computes — [`queries/05_grid_to_latlon.sql`](queries/05_grid_to_latlon.sql)
has the expression, checked against known squares.

A locator is also not a position. Four characters is a 2° × 1° square, about 50 km; six characters
is about 3 km. The source's own `distance_km` and `azimuth` answer most path questions without
coordinates at all.

## Loading

194.41 GiB downloaded in about three hours, two months at a time — the origin served a 137 MB
month at 113 MB/s, so the limit is how fast ClickHouse sorts and writes rather than the network —
and the whole table is 83.24 GiB on disk at 7.87 bytes a row. The files are read by the
ClickHouse server straight from the URL rather than downloaded first, so nothing lands on local
disk and the insert's own `written_rows` is the row count the ledger records.

```
WSPR_JOBS=2 wspr/populate/run.sh          # all 219 months, newest first
WSPR_ONLY=2015-06 wspr/populate/run.sh    # one month
```

No partitioning — `time` leads the sort key instead, so a date range reads only the granules it
needs. An insert that dies halfway through three gigabytes is undone by `drop_parts_of`, which
removes the parts that insert wrote by name. Every monthly file checked holds timestamps from its
own month and no other, and the monitor asserts on every run that the months in the table are
exactly the months the ledger loaded.

One thing to expect while the backfill runs: a bare `SELECT count()` on `wspr_spots` takes
*minutes* rather than milliseconds, and the monitor with it. Measured on 2026-10-16 with two
month-long inserts in flight: 20.9 s against 100 ms for a table nobody was writing, and 153 s at
the worst. It is not the query - query_log shows the trivial-count optimisation working, reading
one row and no parts at all - it is contention with inserts that run for twenty minutes each and
commit a part every few seconds. It goes away when the backfill does, and readers of the published
copy never see it, because nothing is writing to that.

Raw files are **not** mirrored to R2. The origin is faster than our mirror would be, and 195 GB of
copies would cost more to keep than the table does — a trade-off worth revisiting if the archive
ever disappears rather than merely stopping.
