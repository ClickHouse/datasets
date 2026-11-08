# NOAA buoys — meteorological observations from moored buoys and coastal stations

Standard meteorological observations from the moored buoys and coastal stations of the NOAA National
Data Buoy Center: wind, gusts, waves, pressure, air and sea temperature, dew point, visibility and tide,
every ten minutes at a modern buoy and hourly at an old one, going back to 1970. It is the marine
counterpart to the land stations in [`noaa`](../noaa/) and [`noaa_isd`](../noaa_isd/).

- Source: https://www.ndbc.noaa.gov/data/historical/stdmet/ (one file per station and year) and
  https://www.ndbc.noaa.gov/activestations.xml
- Updates: weekly. NDBC finalises a year into the archive during the following spring and revises it
  afterwards, so the last two years are reloaded and everything older is left alone.
- License: public domain (work of the United States government)

## Tables

| Table | Rows | Description |
|---|---|---|
| `ndbc_observations` | ~630 M | one observation: `station`, `time`, and the measurements, all `Nullable` |
| `ndbc_stations` | ~1.3 k | the station list: name, owner, programme, type, position, and what each one measures |

Measurements are `Nullable` because most buoys do not carry every instrument, and a station that
reports wind may report nothing about waves. The archive writes a missing value as all nines, and the
sentinel differs per column — the loader turns each one into `NULL`, per column, because `999` means
"no reading" for a wind direction while `99` is a perfectly good one.

## The format drifted for forty years

Every variant is still served and the loader reads each file's own header rather than counting columns:

```
1985  YY MM DD hh WD   WSPD GST WVHT DPD APD MWD BAR  ATMP WTMP DEWP VIS
1999  YYYY MM DD hh WD  ...                            (four-digit year)
2006  YYYY MM DD hh mm WD ...                     VIS TIDE   (minutes, tide)
2023  #YY MM DD hh mm WDIR ... PRES ...            (commented header, units line)
```

`WD` and `WDIR` are the same measurement, so are `BAR` and `PRES`, a two-digit year is 19xx, and a
column a given year does not have comes out `NULL`.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table ndbc_buoys ndbc_observations`.

## Example queries

See [`queries/`](queries/).
