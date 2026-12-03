# Mylnikov Geo-Location — the Wi-Fi and cell-tower positions a device without GPS uses

How a device without GPS works out where it is: it lists the Wi-Fi access points and cell towers it can
hear, and asks a database like this one where those were last seen. This is the public dump behind
Alexander Mylnikov's [Geo-Location API](https://www.mylnikov.org/download) — the open-data half of that
lookup, for both radios.

- Source: `https://mylnikov.org/dump2019/wifi.csv` (2.26 GB) and `cell.csv` (8.02 GB)
- Coverage: the dump of 2019-12-22, the last one published
- Updates: none. The API is still live; the dumps stopped at the end of 2019.

## Tables

| Table | Rows | Description |
|---|---|---|
| `mylnikov_wifi` | 37.8 M | one *observation* of an access point: `bssid`, `lat`/`lon`, `updated`. 20.2 M distinct BSSIDs |
| `mylnikov_cells` | 91.3 M | one *observation* of a cell: `radio_type`, `mcc`/`mnc`/`lac`/`cellid`, `lat`/`lon`, `range` in metres, `created`/`updated`. 58.7 M distinct cells |

`mylnikov_wifi` is ordered by `bssid`, so the lookup the dataset exists for — MAC to position — is an
index seek. `mylnikov_cells` is ordered by `(mcc, mnc, lac, cellid)`, which is how a handset names the
cell it is attached to. Both carry `mercator_x`/`mercator_y` materialized from the coordinates with
minmax indices, so a map tile is a range scan.

## Licensing, which is not simply MIT

The **API** is MIT-licensed and the download page says so. The **data** is a compilation of other
people's open datasets, and their terms travel with it:

| Table | Compiled from | License |
|---|---|---|
| `mylnikov_wifi` | openBmap | ODbL 1.0 |
| | OpenWifi.su | GNU FDL |
| `mylnikov_cells` | openBmap | ODbL 1.0 |
| | OpenCellID | CC-BY-SA 3.0 |
| | Mozilla Location Service | CC0 1.0 |

So this is redistributable, but under share-alike and attribution terms rather than MIT's. If you
build on it, attribute the upstream projects, not just the API.

## What it is and is not

Volunteer-collected, so the coverage map is of where people ran wardriving apps rather than where
networks exist — see [`queries/01_where_the_data_is.sql`](queries/01_where_the_data_is.sql). Positions
are where an access point was *observed*, which for anything portable is wherever it happened to be.
The `range` column on cells is the stated accuracy in metres and varies by three orders of magnitude.

The cell table caught the networks mid-transition — GSM being retired, UMTS and WCDMA in service, LTE
arriving. The dump stops in 2019, so there is no 5G in it.

**Neither table has a unique key** — both are compilations, so a row is one source's observation.

**A BSSID is not a key.** The dump is a compilation, so an access point carries one row per upstream
source that saw it: 37.8 M rows over 20.2 M distinct BSSIDs — 4.1 M appear once, 14.6 M twice, 1.5 M
three times, and none more than three. The `data` column is 0 on every row and does not say which
source a row came from.

Those rows usually agree: the positions a BSSID is given differ by **0 m at the median and 7 m at the
ninetieth percentile**. The tail does not — the worst disagree by 16,312 km, opposite sides of the
planet, which is a MAC collision or a device that moved between observations. Averaging a BSSID's rows
is fine for almost all of them and nonsense for a few, so take the spread before trusting the centroid.

The cell table behaves the same way: 91.3 M rows over 58.7 M distinct `(mcc, mnc, lac, cellid)`, each
appearing once or twice. Its duplicates disagree by more — 356 m at the median, 1,833 m at p90 — which
is what you would expect, because a cell's position is the centroid of its coverage rather than a
tower, and two sources triangulating the same cell will not land in the same place. That is also why
`range` is often kilometres. 58.7 M is well above the ~32 M the project's own page quotes; that figure
predates the final dump.

The Wi-Fi `updated` timestamps run from April 2015 to September 2016, even though the dump itself is
from December 2019 — that half of the database had stopped being refreshed three years before it was
published.

Rows with impossible coordinates, and the Null Island pile at (0, 0), are dropped at load.

## Loading it

```bash
./mylnikov/populate/run.sh
```

Both files are mirrored into the bucket's `raw/` prefix, which most datasets here do not bother with.
These earn it: the dumps stopped in 2019 and are served from a personal site, so the mirror is the
difference between this being reproducible in five years and not.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table mylnikov_wifi`.

## Example queries

See [`queries/`](queries/).
