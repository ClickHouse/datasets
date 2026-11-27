# fr_fuel_prices — every price at every French filling station since 2007

64.6 million price reports from 19,511 filling stations: every time a French station reported a
pump price to the government, from January 2007 to last night. Plus where each station is, what
it offers, when it is open, and every shortage and closure it declared.

- Source: [prix-carburants.gouv.fr](https://www.prix-carburants.gouv.fr/rubrique/opendata/) yearly
  archives, `https://donnees.roulez-eco.fr/opendata/annee/<YYYY>` (one zip per year, 460 MB in all)
- Ministère de l'Économie, des Finances et de la Souveraineté industrielle et numérique, under the
  [Licence Ouverte / Open Licence 2.0](https://www.etalab.gouv.fr/licence-ouverte-open-licence/)
- Raw zips mirrored at `raw/fr_fuel_prices/annee/<year>.zip`
- Updates: nightly full rebuild at 01:40 UTC, after the source regenerates the current year

## Tables

| Table | Rows | Description |
|---|---|---|
| `fr_fuel_prices` | 64.6 M | one row per price report: station, fuel, time, euros per litre |
| `fr_fuel_prices_stations` | 238,556 | one row per station per year: coordinates, postcode, address, services, hours |
| `fr_fuel_prices_outages` | 994,058 | shortages - a station out of a fuel, from when to when |
| `fr_fuel_prices_closures` | 14,704 | temporary and definitive station closures |
| `fr_fuel_prices_files` | 20 | the yearly files and what the parser counted in each |

## Why this exists

Since 2007 every French station selling more than 500 m³ a year has been required to report each
change of a pump price, which the government publishes so drivers can compare. That makes it one
of the very few complete, station-level retail price records anywhere: not a survey or an index,
but the price on the totem, at roughly 10,000 stations, for twenty years.

```sql
SELECT p.year,
       round(avgIf(toFloat64(p.price), s.road_type = 'A'), 3) AS motorway,
       round(avgIf(toFloat64(p.price), s.road_type = 'R'), 3) AS elsewhere
FROM datasets.fr_fuel_prices AS p
JOIN datasets.fr_fuel_prices_stations AS s ON s.station_id = p.station_id AND s.year = p.year
WHERE p.fuel = 'Gazole' AND p.price BETWEEN 0.3 AND 4
GROUP BY p.year ORDER BY p.year
```

Diesel on a motorway cost 10 cents a litre more than elsewhere in 2007 and 17 cents more in 2025.

## Things to know before querying

- **A row is a report, not a change.** Stations re-send an unchanged price: 22% of rows in 2007 and
  about half since 2015 repeat the row before. For the price at a moment, take each station's latest
  report at or before it (`argMax(price, time)`).
- **The unit changed in 2022.** The files for 2007-2021 give thousandths of a euro (`1304`), from
  2022 euros (`1.304`). `price` is euros throughout; the conversion is by file year, measured, not
  guessed from the digits.
- **Junk is kept.** Stations sometimes key in 0.001 or 9.999; 1,554 rows (0.002%) are outside
  0.30-4 euros. Filter with `price BETWEEN 0.3 AND 4` for averages. 16,896 rows in the 2015 and
  2016 files are exact duplicates of another row, as published.
- **Times are French local time** as the station reported them.
- **Shortages and closures repeat across years.** Each yearly file lists every shortage that
  overlapped its year, so a shortage from 2017 to 2026 is in ten files. Filter on `year`, or
  deduplicate on `(station_id, fuel_id, start)`. `kind` (temporary or definitive) exists from 2017.
- **Stations are described per year.** There is no brand or name in the source. Coordinates were
  published as degrees × 100,000 and are converted; 1,559 station-years (0.65%) have none and a
  handful are plainly wrong (a latitude of 62).
- **Opening hours changed shape in 2017**: one daily range plus excluded days before, a week of
  slots after (`hours`, day 1 = Monday).

## Example queries

See [`queries/`](queries/): the price by month, the 2022 state rebate visible at the pump, the
cheapest departments today, the motorway premium, the October 2022 refinery-strike shortages, and
which fuels stations sell.
