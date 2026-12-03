# Macrostrat — the rock record as tables: stratigraphic columns, units, names, and a harmonised geologic map of the world

[Macrostrat](https://macrostrat.org) (University of Wisconsin–Madison) is a database of the rock
record. Its stratigraphic **columns** divide the continents and ocean drilling sites into regions,
each with an ordered stack of rock **units** - age range, thickness, lithology, environment,
economic attributes - linked to a lexicon of **stratigraphic names**, a set of **timescales**,
fossil collections from the Paleobiology Database and geochemical **measurements**. Its
**geologic map** harmonises nearly nine hundred published maps (USGS, state and national surveys,
global compilations) into one set of polygons at four scales, each matched to units and names.

- Source: the Macrostrat API v2, <https://macrostrat.org/api/v2>
- Coverage: everything the API serves in bulk - every project (North America, ocean drilling,
  New Zealand, Caribbean, South America, ...), every column status, every dictionary, every
  measurement type, every map polygon. Not loaded: map *lines* (faults, contacts) - they exist
  only as vector tiles, with no API route
- Updates: weekly (Mondays) for the tabular tables, each replaced only if its content changed;
  the map polygons are harvested again in full about monthly
- License: **CC BY 4.0** ("All data are licensed under Creative Commons BY 4.0 International",
  [/api/v2/meta](https://macrostrat.org/api/v2/meta)). Cite: Peters, S.E. et al., Macrostrat: a
  platform for geological data integration and deep-time research, https://macrostrat.org. The
  map polygons come from the source maps in `macrostrat_map_sources`; cite those too

## Tables

| Table | Rows (2026-11-29) | Description |
|---|---|---|
| `macrostrat_columns` | 3,878 | stratigraphic columns with their polygon and summary (all projects, all statuses) |
| `macrostrat_units` | 133,418 | every rock unit: ages, thickness, lithologies, environments, palaeo-positions |
| `macrostrat_sections` | 11,884 | gap-bound packages of units within columns |
| `macrostrat_strat_names` | 51,225 | stratigraphic names and their hierarchy (bed to supergroup) |
| `macrostrat_strat_name_concepts` | 43,281 | the definitions behind the names (largely USGS Geolex) |
| `macrostrat_intervals` | 1,717 | time intervals of every timescale, with ages in Ma |
| `macrostrat_minerals` | 6,363 | minerals: formula, crystal system, hardness, lustre |
| `macrostrat_refs` | 1,512 | the publications the columns were compiled from |
| `macrostrat_map_sources` | 876 | the published geologic maps behind the polygons |
| `macrostrat_map_polygons` | ~4 million (estimated, see below) | geologic map polygons at four scales, MultiPolygon |
| `macrostrat_fossils` | 52,212 | PBDB collections matched to units |
| `macrostrat_measurements` | hundreds of thousands (estimated) | sample measurements: U-Pb ages, isotopes, geochemistry, one row per sample and type |
| `macrostrat_drilling_sites` | 3,731 | DSDP/ODP/IODP holes behind the ocean columns |
| `macrostrat_definitions` | 934 | the small dictionaries: lithologies, environments, econs, timescales, projects, ... |
| `macrostrat_loads` | one per content change | the ledger |

Every table except the polygons keeps the API's record whole in `doc` (JSON as a String); the
typed columns are `DEFAULT` expressions over it, so the record and its typed view cannot drift
apart, and anything not broken out (lithology proportions, references, nested attributes) is a
`JSONExtract` away.

## How it is loaded

There is no database dump - Macrostrat's FAQ says so - so everything comes from the API.

- **Tabular tables**: `?all` on each dictionary, and one request for all projects and all statuses
  for columns, units, sections and fossils (units is a 250 MB response). Measurements refuse
  `?all`, so they are fetched one measurement type at a time (124 requests). Each table is built
  in a staging table, held to the number of records the API returned, and swapped in; a table
  whose content hashes the same as the last load is skipped. Under an hour.
- **Map polygons**: `/geologic_units/map` refuses a request without a filter but accepts a list of
  `map_id`s, and map_ids are dense integers (about 0.6 M to 5.2 M as of 2026-11-29). So
  `harvest_polygons.py` walks them a thousand at a time - about 4,600 requests, one at a time,
  ~11 MB of GeoJSON each for a dense block (~50 GB in all), several hours - into gzip files that
  let an interrupted harvest resume, then loads them in one insert. The walk ends after a million
  ids of nothing. Stored, the polygons are roughly 3.7 KB each (measured on 3,000), so ~15 GB
  for the whole map.

Traps found on the way:

- **Errors arrive as HTTP 200.** The API answers many bad requests with `200` and
  `{"error": ...}`, and some (`/sections?all`) with a `500` and an empty message. Every response
  is checked for a `success` body.
- **Status filters overlap.** Asking for units one status at a time returns 258 units under both
  `active` and `in process`; the combined request returns each unit once (133,418, the same as the
  database's own count). The unit record carries no status, so a unit's status is its column's
  (`macrostrat_columns.status_code`).
- **Numbers come as strings, sometimes.** `lat` is `"34.85300"` in one route and `34.853` in the
  next; the typed columns read both.
- **The sources' feature counts lag.** `/defs/sources` sums to 2,996,049 features, `/stats` says
  2,540,323 polygons, and the map_id space is fuller than either; the loader refuses a full harvest
  below 90% of the sources' sum, and the monitor checks that nearly every source has polygons.
- **Scales overlap.** Most ground is covered by a tiny, a small, a medium and a large scale map.
  Filter on `scale` before summing areas.
- The PostgREST endpoint at `/api/pg` exposes raw tables, including test views; it is
  undocumented and is not used.

## Example queries

See [`queries/`](queries/).
