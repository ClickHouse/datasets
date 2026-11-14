# NASA FIRMS active fires — every thermal anomaly VIIRS detects, worldwide

Active fire and thermal anomaly detections from the VIIRS instrument on the Suomi NPP satellite (375 m
resolution), as distributed by NASA's Fire Information for Resource Management System: location, time,
brightness temperature, fire radiative power and confidence, for a curated list of about 95 countries with
the most fire activity, since 2012.

- Source: https://firms.modaps.eosdis.nasa.gov/ country yearly archives (`data/country/viirs-snpp/<year>/viirs-snpp_<year>_<Country>.csv`); attribution required
- Updates: weekly. **The source is a year behind by construction** - FIRMS publishes one file
  per country per year and only once that year has ended, so the table reaches 31 December of
  the last completed year and no further. The weekly run reloads the two most recent published
  years, because they are still revised (ReplacingMergeTree; superseded rows disappear on merge)

## Tables

| Table | Rows | Description |
|---|---|---|
| `firms` | 100 M+ | One row per detection |

## Example queries

See [`queries/`](queries/).
