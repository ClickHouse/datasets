# Mining footprint — the land the world's mines occupy, traced from satellite imagery

Three independent global maps of mining land, as polygons: open pits, waste-rock dumps, tailings
dams, heap-leach pads, processing plants and the ponds and roads between them. They were drawn
by hand, by people looking at satellite images around the coordinates of known mines, and they
are the standard reference for how much of the Earth's surface mining uses — about 100,000 km²,
roughly the area of Iceland.

- Sources:
  - **Maus et al., Global-scale mining polygons, Version 1** (2020) —
    [doi:10.1594/PANGAEA.910894](https://doi.org/10.1594/PANGAEA.910894), 21,060 polygons, 57,278 km²
  - **Maus et al., Version 2** (2022) — [doi:10.1594/PANGAEA.942325](https://doi.org/10.1594/PANGAEA.942325),
    44,929 polygons, 101,583 km²; paper: Maus et al. (2022), *An update on global mining land use*,
    Scientific Data 9, 433, [doi:10.1038/s41597-022-01547-4](https://doi.org/10.1038/s41597-022-01547-4)
  - **Tang & Werner, Global mining footprint mapped from high-resolution satellite imagery** (2023) —
    [doi:10.5281/zenodo.7894216](https://doi.org/10.5281/zenodo.7894216), 74,548 polygons, 65,585 km²;
    paper: Communications Earth & Environment 4, 134, [doi:10.1038/s43247-023-00805-6](https://doi.org/10.1038/s43247-023-00805-6)
- Rows: **140,537** polygons; about 360 MB of downloads, ten minutes to load (most of it Zenodo's
  300 MB shapefile, which arrives at about 0.5 MB/s)
- Updates: none. Each source is a DOI-registered version that never changes in place; a new
  version would be a new DOI and a new `source` here
- License: **Maus v1 and v2: [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)** —
  attribution, and anything you derive from them and distribute must carry the same license.
  **Tang & Werner: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)**. Cite the papers above.

## Tables

| Table | Rows | Description |
|---|---|---|
| `mining_polygons` | 140,537 | One polygon per row: `source` (maus_v1, maus_v2, tang_werner), the source's id, country (Maus), the source's area in km², the outline as a WGS 84 `MultiPolygon`, and a bounding-box centre for filtering |
| `mining_area_per_country` | 266 | Maus's own per-country summary (km² and polygon count) for each version, kept as the source's count to check the polygons against |

## The three maps are the same mines drawn three times

Never sum across `source`. Maus v2 supersedes v1 (same method, 34,820 mine coordinates instead of
~6,000, artisanal and small-scale mining added) — v1 is kept because it is cited and because
`v2 − v1` is a map of what the first pass missed. Tang & Werner is a different team and a
different definition: they trace each feature's own edge and leave out the ground between pits
and dumps, where Maus draws one outline around the whole site. Hence more polygons and less area.
At Bingham Canyon, Utah, Maus has one 42.9 km² polygon and Tang & Werner 34.3 km².

## What was done to the geometry

- **Maus v2's rings run the other way round from v1's** — every one of its 44,929. Point-in-polygon
  does not care; `areaSpherical` does, and returned minus the area for all of v2. The loader
  normalises every ring to ClickHouse's orientation (outer clockwise, holes counter-clockwise).
- **Tang & Werner ship projected coordinates** — EASE-Grid Global, a cylindrical equal-area
  projection on the WGS 84 ellipsoid with standard parallel 30°. `shp.py` inverts it with Snyder's
  ellipsoidal formulas. The monitor checks every polygon's recomputed area,
  `areaSpherical(geom) * 40589732.5` (mean Earth radius² in km²), against the source's own: all
  140,537 agree within 0.75% (the residue is sphere-versus-ellipsoid).
- **Tang & Werner's `Name` field is kept as `label`, and it is not a commodity.** 90% of values are
  the digitising tool's defaults — "Placemark", 多边形 ("polygon"), 未命名多边形 ("unnamed polygon")
  — and most of the rest are single digits.

## What is not here

- The rasters both Maus versions ship (mining area per 30″, 5′ and 30′ cell) — derived from the
  polygons, and computable from them.
- The 1,000-point validation sets that come with Maus (their accuracy assessment, not mining land).

## Attach

```sql
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table mining_footprint mining_polygons`.

## Example queries

See [`queries/`](queries/).
