# GM-SEUS — every solar farm in the contiguous United States, down to the panel row

20,565 ground-mounted solar projects, the 33,253 arrays they consist of, and the outlines of 5.4 million
rows of panels, with capacity, year, mount, tilt, spacing and battery storage.

- Source: [GM-SEUS](https://doi.org/10.5281/zenodo.14827818) v3.0 (2026-12-29), Michigan State University;
  described in [Stid et al., *Scientific Data*, 2025](https://doi.org/10.1038/s41597-025-05862-4). One
  1.8 GB zip on Zenodo, no credentials.
- Coverage: the 48 contiguous states and DC, installed 1985 to 2026; the inputs are as of November 2026.
  No Alaska, Hawaii or territories, and no rooftop solar.
- Updates: monthly check; there were three releases in 2026
- License: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), with stricter terms on some rows; see below

## Tables

| Table | Rows | Description |
|---|---|---|
| `gmseus_projects` | 20,565 | one installation: name, capacity, year, storage, boundary |
| `gmseus_arrays` | 33,253 | one block of adjacent rows of the same year; `project_id` |
| `gmseus_panel_rows` | 5,419,174 | the outline of one row of panels; `array_id` |
| `gmseus_inverters` | 11,223 | inverter locations at 944 projects; `project_id` |
| `gmseus_naip_panel_rows` | 3,092,623 | supplement: rows as extracted from aerial images, with image date and quality measures |
| `gmseus_naip_arrays` | 12,009 | supplement: the arrays around those rows |
| `gmseus_exclusions` | 6,754 | outlines that are *not* ground-mounted solar: rooftops and mistakes of the sources |

About 1.2 GiB. The supplement overlaps the main tables, so do not add them together. Its `panel_id` and
`tmp_array_id` are its own and match nothing in the main tables.

## The licence depends on the row

GM-SEUS is published under CC BY 4.0, but it is compiled from other datasets, and `source` says which one a
boundary came from. Two of them have stricter terms, according to the licence list the authors ship:

- `TZSAM*` (TransitionZero Solar Asset Mapper): **CC BY-NC 4.0**, non-commercial; 2,704 projects
- `OSM*` (OpenStreetMap): **ODbL**, attribution and share-alike; 5,921 projects and 1.4 million panel rows

The rest are public domain (USPVDB), CC BY 4.0 (`CECSFC`, `CCVPV`, `WestUS`), MIT (`CWSD`, `GRW`), ODC-BY
(`SATLAS`) and the NLR data disclaimer (`PanelSeg`). For commercial use, filter with `source NOT LIKE 'TZSAM%'`.

## A third of the capacity is an estimate

`capacity_mw_dc` is the reported capacity where a source reports one, and otherwise the estimate from the
panel area. 14,159 projects, with 86.9 of the 265.5 GW, have only the estimate, which can be recognised by
`capacity_mw_dc = capacity_mw_dc_estimated`. Most of that (70.7 GW) is at projects where no panel row was
detected, so even the panel area is a guess from the outline. The four largest "projects" are of this kind, up
to an implausible 2 GW. For a ranking, use only reported ones, as [`queries/03`](queries/03_largest_projects.sql) does.

Capacity is DC, the nameplate of the panels. Wind and grid statistics are AC; compare them with `capacity_mw_ac`.
The arrays of a project share its capacity by area: sum projects or arrays, never a join of the two.

## Other things to know

- **Azimuth is the way a row faces, for trackers too.** The source's documentation says that for single-axis
  trackers it is the direction of the long edge. The outlines say otherwise: in a 10% sample, 99.9% of tracker
  rows run north to south, and their azimuth is near 90 or 270.
- **Tilt is mostly made up.** 8,137 of the 12,725 arrays with a tilt have an estimate from latitude alone, which the
  authors say is about 12 degrees too steep. They plan to fix it in the next release.
- **Not every row was found.** 9,329 arrays have no panel rows, and a long row may be split in two.
- **Known gap in v3.0:** arrays and rows from OpenStreetMap are missing for Washington State and for New York State outside
  New York City. The authors put it at 0.84 km² out of 4,486.
- `module_type` is `c-si` also when nobody reported it.
- `storage = 'Unknown'` does not mean there is none.
- Ids are renumbered in every release. Do not keep them.
- Missing numbers are `NULL` here; the source writes -9999.

## Coordinates

The source is in EPSG:6350, an equal-area projection in metres. The loader converts it to longitude and latitude in
SQL and rounds to 7 decimals (1 cm). The formula agrees with the forward projection within 2 mm, and the
areas of the converted outlines agree with the published ones within 0.3% at the median. NAD83 is treated as WGS 84, which is off
by 1 to 2 m.

## Loading

```
gmseus/populate/run.sh      # about 20 minutes to download, a few to load
```

The loader asks Zenodo for the newest release, checks the MD5, and loads the eight GeoPackages with
clickhouse-local. A release redraws everything, so all tables are replaced, and only once all are complete.

Not loaded: the digitizing notes and the CSV files, which repeat the attributes of the GeoPackages.

## See also

- [`us_wind_turbines`](../us_wind_turbines/) — the same idea for wind; joins by `state`
- [`eia930`](../eia930/) — hourly US electricity generation, including solar
- [`osm`](../osm/) — OpenStreetMap itself, which has solar farms of the whole world
