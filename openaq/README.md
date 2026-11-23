# openaq — the world's air quality, hour by hour, since 2015

Measurements from government reference monitors, research instruments and low-cost air
sensors around the world — PM2.5, PM10, ozone, NO₂, SO₂, CO, black carbon and more — as
aggregated by [OpenAQ](https://openaq.org) from hundreds of public sources and published in its
open archive on AWS.

- Measurements: [`s3://openaq-data-archive`](https://docs.openaq.org/aws/about), anonymous,
  one gzipped CSV per location per local day — 25.7 million files and 3.14 billion rows across
  56,534 locations (counted 2026-11-22)
- Locations and licences: [OpenAQ API v3](https://docs.openaq.org/), which needs a free key
  (`OPENAQ_API_KEY` in `config.env`)
- Licence: **varies by data provider**; see below. OpenAQ asks to be credited as the
  aggregator, and most providers' licences require attribution of the provider as well —
  `openaq_locations.license_names` and `openaq_licenses` say which.
- Updates: daily. OpenAQ writes a day's file 72 hours after the day ends in the location's time
  zone, so the newest data is three to four days old.

## Tables

| Table | Rows | Description |
|---|---|---|
| `openaq_measurements` | 3.14 B | One per sensor per reported time |
| `openaq_locations` | tens of thousands | Every location the API knows: place, operator, provider, reference monitor or sensor, licences, and whether it is loaded |
| `openaq_licenses` | one per licence | The licences providers publish under, with what each permits |
| `openaq_files` | ~25.7 M | The load ledger: every archive file loaded, with its Last-Modified |

## Licences, and what is left out

The archive carries no licence; each provider publishes under its own terms, and OpenAQ's
[terms of use](https://docs.openaq.org/about/terms) make those terms binding on whoever uses the
data. OpenAQ records twelve licences (`openaq_licenses`), and as of 2026-11-23 exactly one of
them forbids anything: the ACT Government's copyright terms, which do not allow commercial use,
cover four monitors in Canberra. **A location whose recorded licence forbids commercial use or
redistribution is left out** — listed in `openaq_locations` with `included = false` and the
reason in `excluded_because` (`queries/05`), with no rows in `openaq_measurements`.

Everything else is in, including two groups whose terms OpenAQ does not record:

| | Locations | Share of the archive's files |
|---|---|---|
| Licence recorded, permits commercial use and redistribution | 19,644 | 77% |
| **No licence recorded** — all of China (ChinaAQIData), Korea, India's CPCB, Chile, Thailand, the Netherlands, Taiwan and more | 6,094 | 17.5% |
| **Not in the API at all** — mostly retired (747 reported in the last 30 days) | 30,792 | 5.4% |
| ACT Government, excluded | 4 | 0.03% |

Leaving out the unlicensed groups would have removed whole countries over an empty field.
They are published openly by OpenAQ on AWS Open Data, under terms in which data publishers
grant OpenAQ the right to redistribute; if you build on them commercially, check the original
provider's terms. `openaq_locations.license_names` is empty for the first group, and the second
has no row in `openaq_locations`.

Licences are judged per location, not per period: a location that was under a restrictive
licence for part of its history is excluded for all of it.

## Reading the measurements

**Values are as reported, not quality-controlled.** Negative concentrations occur (an AirNow
station in Albuquerque reports gases down to -0.0006 ppm), and so can stuck or implausible readings. Filter to a plausible range for the
parameter before averaging; the example queries do.

**Reference monitors and air sensors are different instruments.** `openaq_locations.is_monitor`
separates regulatory-grade monitors from low-cost sensors, whose optical PM2.5 readings run high
in humid air. Averaging both together measures the mix
of instruments as much as the air.

**Check the units before comparing.** The same gas arrives in ppm, ppb or µg/m³ depending on the
provider: group or filter by `units` along with `parameter`.

**Time.** `datetime` is UTC, converted from the local time with offset the archive publishes;
`utc_offset` (minutes) gives the local clock back, daylight saving included —
`datetime + INTERVAL utc_offset MINUTE`. A file covers one local day, so its last row can be
midnight of the next.

**A row's location is the row's, not its file's.** Some 2021 files of the Polish GIOS network
carry a neighbouring station's readings — `location-60180-20210109.csv.gz` holds 71 rows of
location 60181, with 60181's own sensor and name, and 60181 has no file of its own for that day.
The rows are loaded under the location they name, so `openaq_files.location_id` (taken from the
path) and `openaq_measurements.location_id` do not always agree for those files.

**Some rows carry the longitude twice.** 2,242 mobile-campaign locations in Korea and Hong
Kong (2021–2022) publish `lat` equal to `lon` — `114.2069, 114.2069` — in 20,082,075 rows, 0.6%
of the table. The real latitude is not in the archive, and these locations are not in the API
to recover it from; they are loaded as published. `WHERE lat != lon` leaves them out of a map.

**Rows without a position are skipped.** A row whose file gives neither latitude nor longitude
is not loaded (lat and lon are not Nullable here). Three such rows were seen, from a test location
(397216) on 2022-12-04; a coordinate that is present but not a number stops the load instead.

**Patched files and FINAL.** OpenAQ re-publishes files when it back-fills a gap, and the daily
update reloads any file whose Last-Modified has moved. The table is a `ReplacingMergeTree` on
`(parameter, location_id, sensor_id, datetime)`, so the newer version replaces the older at the
next merge; until then a re-published hour is counted twice. `FINAL` is exact; for most
aggregates the difference is far below the noise.

## Example queries

See [`queries/`](queries/).

```sql
-- Mean PM2.5 over the last year by country, reference monitors only.
SELECT l.country, round(avg(m.value), 1) AS pm25_ugm3, uniqExact(m.location_id) AS monitors
FROM datasets.openaq_measurements AS m
INNER JOIN (SELECT id, country FROM datasets.openaq_locations WHERE is_monitor) AS l ON l.id = m.location_id
WHERE m.parameter = 'pm25' AND m.datetime >= now() - INTERVAL 1 YEAR AND m.value BETWEEN 0 AND 1000
GROUP BY l.country HAVING monitors >= 5
ORDER BY pm25_ugm3 DESC LIMIT 30
```

## How it is loaded

Each run refreshes the location and licence metadata from the API, lists the whole archive
with its Last-Modified times (nine parallel listings, about 11 minutes, no downloads), and loads every file of a
location not excluded by licence whose `(path, Last-Modified)` is not in `openaq_files` — the full history on
the first run, then new and patched files. Files are read straight from S3 by the writer, a
whole location or month per glob where everything in it is pending, in batches of up to 40,000
files, eight at a time. Parsing is strict: a non-numeric value, a timestamp in an unexpected
format, or a row whose location does not match its file's path fails the batch rather than
loading as zeros, and three failed batches stop the run.
