# US wind turbines — every utility-scale turbine in the United States

77,839 turbines, one row each, located to within a few metres and tagged with the project they
belong to, their manufacturer and model, hub height, rotor diameter and nameplate capacity.

- Source: [USWTDB](https://energy.usgs.gov/uswtdb/) — USGS, Lawrence Berkeley National
  Laboratory and the American Clean Power Association. A 1.7 MB zip, no credentials.
- Coverage: the whole US including Alaska, Hawaii, Puerto Rico and Guam; projects from 1982 to
  2026
- Updates: monthly check; USWTDB refreshes about quarterly
- License: public domain (work of the US government)

## Tables

| Table | Rows | Description |
|---|---|---|
| `us_wind_turbines` | 77,839 | one turbine: where it is, how big, whose, and in which project |

## The two capacity columns are in different units

`turbine_capacity_kw` is **kilowatts**. `project_capacity_mw` is **megawatts**. A 4,200 kW
turbine sits in a 250 MW project, and confusing them is out by a factor of a thousand.

Worse, `project_capacity_mw` is repeated on every turbine of the project, so summing it over
turbines counts the project once per turbine:

```sql
SELECT project_name,
       round(sum(turbine_capacity_kw) / 1000, 1) AS correct_mw,   -- 1,055.6
       round(sum(project_capacity_mw), 1)        AS wrong_mw      -- 397,961.2
FROM datasets.us_wind_turbines
WHERE project_name = 'Western Spirit' GROUP BY project_name;
```

For installed capacity, **sum `turbine_capacity_kw`**, or take `any(project_capacity_mw)`
grouped by project. The monitor checks both columns independently for scale and then checks they
agree with each other, which is what would catch either one changing units in a future release.
[`queries/04`](queries/04_the_units_trap.sql) shows it for the ten largest wind farms.

## About 6% of turbines have no specification

Manufacturer, model, capacity, hub height and rotor diameter are each missing for 6–7% of rows:
the turbine was confirmed from aerial imagery but never matched to a model. Those columns are
`Nullable` so `avg()` skips them rather than averaging in zeroes — a turbine of unknown size is
not a turbine of no size. `attribute_confidence` and `location_confidence` are the project's own
1-to-3 quality flags and say which rows to trust.

## The coordinates are the turbine, not the project

Which is what makes this usable for anything spatial — setback distances, viewsheds, wake
interference, bird strike studies. One turbine is in Guam at 144.72° **east**, on the far side of
the antimeridian, which a bounding box of negative longitudes silently excludes.

## Loading

```
us_wind_turbines/populate/run.sh      # seconds
```

The file name carries the version and changes every release (`uswtdb_V9_1_20260928.csv`), so
nothing in the loader names it: the zip is unpacked and whatever single CSV it holds is loaded.
The table is replaced whole, which is the only correct way to take it — a release restates the
whole database, including corrections to turbines recorded years ago and removals of ones that
turned out not to exist.

## Not here: Canada

The Canadian Wind Turbine Database is the obvious companion, but
`ftp.maps.canada.ca` did not respond when this was built. Worth retrying.

## See also

- [`eia930`](../eia930/) — hourly US electricity generation by source, including wind;
  `eia_id` here is the EIA plant code
- [`opsd`](../opsd/), [`energy_charts`](../energy_charts/), [`neso`](../neso/) — the European
  equivalents on the generation side
