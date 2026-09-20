# Mylnikov Geo-Location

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
| `mylnikov_wifi` | ~34 M | one access point: `bssid`, `lat`/`lon`, `updated` |
| `mylnikov_cells` | ~32 M | one cell: `radio_type`, `mcc`/`mnc`/`lac`/`cellid`, `lat`/`lon`, `range` in metres, `created`/`updated` |

`mylnikov_wifi` is ordered by `bssid`, so the lookup the dataset exists for — MAC to position — is an
index seek. `mylnikov_cells` is ordered by `(mcc, mnc, lac, cellid)`, which is how a handset names the
cell it is attached to. Both carry `mercator_x`/`mercator_y` materialized from the coordinates with
minmax indices, so a map tile is a range scan.

## Licensing, which is not simply MIT

The **API** is MIT-licensed and the download page says so. The **data** is a compilation of other
people's open datasets, and their terms travel with it:

| Table | Compiled from | Licence |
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
