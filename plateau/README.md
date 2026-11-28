# PLATEAU — 29 million Japanese buildings from the government's 3D city models, with height, use, age and flood risk

Every building in the Japanese government's open 3D city models: its footprint, measured height,
storeys, use, year of construction and address, the urban-planning survey behind it, where its
data came from, and every flood, tsunami, storm-surge and landslide zone it stands in. 29.3
million buildings in 303 municipalities, from Sapporo to Naha.

- Source: [FLATEAU v2](https://source.coop/pacificspatial/flateau-2-0) by
  [Pacific Spatial Solutions](https://pacificspatial.com), a fixed-schema GeoParquet conversion of
  [Project PLATEAU](https://www.mlit.go.jp/plateau/) (国土交通省, the Ministry of Land,
  Infrastructure, Transport and Tourism). Found through
  [Mark Litwintschik's write-up](https://tech.marksblogg.com/japanese-building-footprints.html).
- Coverage: the municipalities PLATEAU has modelled - 303 of Japan's ~1,720, in 45 of the 47
  prefectures (none yet in Yamagata or Fukui), weighted to the big cities; surveys of fiscal
  years 2020 to 2025
- Updates: weekly check of FLATEAU's manifest; a change reloads everything
- Size: 29,290,201 buildings (27,580,815 distinct) and 104 million rows in all, 6.7 GiB compressed (2026-11-28); 11.9 GiB of Parquet at the source
- License: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), see
  [Licence and attribution](#licence-and-attribution)

## Tables

| Table | Rows | Description |
|---|---|---|
| `plateau_buildings` | 29,290,201 | one building: footprint (`MultiPolygon`), centroid, height, storeys, use, construction year, address, real-estate IDs |
| `plateau_building_details` | 29,290,201 | the urban-planning survey of the same building: floor area, structure, fireproofing, zoning, use by floor, vacancy |
| `plateau_building_data_quality` | 29,290,201 | what each building's geometry and attributes were made from: map scale, source material, how the height was obtained |
| `plateau_building_risks` | 45,282,306 | one building in one hazard zone: river flood, tsunami, storm surge, inland flood, landslide or reservoir failure, with depth or zone type |
| `plateau_large_customer_facilities` | 42,348 | large shops and customer-attracting facilities in 35 municipalities: name, store floor area, opening year, key tenants |
| `plateau_datasets` | 303 | one PLATEAU dataset (a municipality in a survey year): fiscal year, spec version, row counts, bounding box |

Every table carries `dataset_id` and `gml_id`, and they join on the pair. `gml_id` alone is not
unique: see [Border buildings](#border-buildings-appear-twice).

## What PLATEAU is

PLATEAU is MLIT's programme, started in 2020, to build open 3D models of Japanese cities and
publish them as CityGML. A municipality is modelled from aerial survey and laser scanning,
combined with the city's own urban-planning basic survey (都市計画基礎調査), which is where the
use, structure, age and floor area come from. Some cities add more: textures and roof shapes
(LOD2), the hazard maps, real-estate IDs, large retail facilities.

FLATEAU takes the footprint (LOD0) and the attributes out of the CityGML and writes the same set
of Parquet tables for every municipality, NULL where the source has nothing, and adds a few
measurements of its own computed from the 3D geometry: `cal_area_m2`, the bounding box, and
`cal_height_m`, the height of the model. This is that conversion, all municipalities in one
table each.

The text is Japanese, as in the source - `usage` is 住宅, 共同住宅, 商業施設 - and every coded
column has a `_code` beside it from PLATEAU's code lists, which is the stable thing to filter on.

## Things to know before counting

**Coverage is PLATEAU's, not Japan's.** 303 municipalities: every Tokyo ward and most of the big
cities, plus a scattering of towns that applied to the programme. A national figure computed here
is a figure for those places. `plateau_datasets` lists them.

**One survey per municipality, of different years.** Each municipality appears once, at its
latest PLATEAU dataset, which may be 2020 or 2025 (`fiscal_year`). Compare years before comparing
cities.

**Attributes are as complete as the city's survey.** Every building has a footprint, and 93%
a `measured_height`. The rest depends on the municipality's urban-planning survey: storeys for
54%, construction year for 18%, a known use for 63% (`usage` is empty for 4.0 million and 不明,
unknown, for 6.7 million). No municipality with more than 300,000 buildings records construction
years - Tokyo's wards have none - while Kyoto city has them for 80%. In
`plateau_building_details` the structure type is filled for 52% and total floor area for 31%.
Group by `city` before averaging anything.

**Heights can disagree.** `measured_height` is the survey's figure and `cal_height_m` the span
of the 3D model; usually close, occasionally not. Tokyo Skytree is measured at 355.5 m (it is
634 m) over a model of its 28 m base.

### Border buildings appear twice

PLATEAU delivers a mesh tile on a municipal border with every municipality it touches, so a
building near the border is in each of their datasets with the same `gml_id`. In the 2025
surveys of Tokyo's wards and Tama cities that is a lot: 1,709,386 rows (5.8%) repeat a building already in another dataset - Nakano and Suginami share 41,134,
Adachi and Katsushika 40,732. Use `LIMIT 1 BY gml_id` for one row per physical building, and
`uniqExact(gml_id)` rather than `count()` to count buildings across municipalities.

FLATEAU also publishes a de-duplicated footprint layer partitioned by KD-tree
(`flateau-v2-kdtree`); it is the same buildings with only the footprint attributes, so it is not
loaded separately.

## The tables in more detail

`plateau_buildings` merges FLATEAU's `building_lod0` (footprints) and `building_centroid_lod0`
(the same rows with the centroid as a point): the centroid becomes `lon`/`lat`, which the sort
key is built from. The footprint is a `MultiPolygon` because 426 buildings in Yokohama, Nagoya,
Osaka, Kitakyushu and Kakegawa are several pieces under one id; for all others it is one polygon,
`footprint[1]`, whose outer ring is `footprint[1][1]`. Coordinates are JGD2011 longitude/latitude
(EPSG:6668), which agrees with WGS 84 to well under a metre.

`plateau_building_risks` is FLATEAU's six hazard tables in one, with `hazard` saying which. A
building can appear many times - once per river, per scenario (`scale`: L1 planned, L2 maximum
assumed) and per hazard - so count with `uniqExact(dataset_id, gml_id)`. `admin_type`, `scale`
and `duration` exist for river flooding only, and `area_type` for landslides only.

Two things are changed from the source, both to stop a value being misread:

- `creation_date` is NULL where the source has its placeholder 0001-01-01; ClickHouse's
  `Date32` starts at 1900 and would otherwise clamp it to 1900-01-01.
- `description_code` in the hazard table is text, because five hazard tables have it as text and
  the landslide table as a number.

Column names are FLATEAU's, including `serial_number_of_building_certicication`.

## Examples

```sql
-- How tall Japanese cities are.
SELECT city, count() AS buildings, round(median(measured_height), 1) AS median_m,
       round(countIf(measured_height > 31) / count() * 100, 2) AS pct_over_31m
FROM datasets.plateau_buildings WHERE measured_height > 0
GROUP BY city HAVING buildings > 100000 ORDER BY median_m DESC LIMIT 10
```

```sql
-- Buildings around Tokyo Station, nearest first. The station is on the border of Chiyoda and
-- Chuo wards, so without LIMIT 1 BY gml_id every building here comes back twice.
WITH 139.7671 AS lon0, 35.6812 AS lat0
SELECT gml_name, usage, measured_height, storeys_above_ground,
       round(geoDistance(lon, lat, lon0, lat0)) AS metres
FROM datasets.plateau_buildings
WHERE lon BETWEEN lon0 - 0.003 AND lon0 + 0.003 AND lat BETWEEN lat0 - 0.003 AND lat0 + 0.003
ORDER BY metres LIMIT 1 BY gml_id LIMIT 20
```

More in [queries/](queries/): coverage, the tallest buildings, the age of Tokyo, flood exposure
by city, one building across all tables, and a density map drawn as a PNG.

## Loading

`populate/run.sh` downloads FLATEAU's manifest (`items.parquet`) and every file it lists - 1,981
Parquet files, 11.9 GiB - checking each against the size the manifest gives. It then loads each
table into a staging table in batches of whole municipalities up to two million rows (one insert
of all 29 million footprints needed ~27 GiB on the server; a batch stays under 2 GiB), checks
every batch's count against the manifest's row counts, and swaps all six tables in at the end.
A failed run leaves the published tables untouched. The whole load takes about 15 minutes.
`update/run.sh` runs it weekly; it does nothing unless the manifest has changed.

The loader refuses to proceed if the files of one table do not share a schema, or have a column
the target table lacks - both would otherwise load wrong data without an error.

## Licence and attribution

FLATEAU is published under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/):

> (c) Pacific Spatial Solutions, inc. CC-BY. This data is made available under a Creative Commons
> Attribution 4.0 International license. Original building data are from PROJECT PLATEAU
> (https://www.mlit.go.jp/plateau/)

> 出典：国土交通省PLATEAU (https://www.mlit.go.jp/plateau/)
> 「3D都市モデル（Project PLATEAU）」（国土交通省）をもとにジオメトリから各種統計データを算出しオンラインまたはGISソフトウェアで利用しやすいフォーマットに変換。Pacific Spatial Solutions株式会社 作成

PLATEAU's own [terms of use](https://www.mlit.go.jp/plateau/site-policy/) apply to the underlying
data as well: the Japanese government's Public Data License v1.0 (公共データ利用規約 第1.0版),
which MLIT states is compatible with CC BY 4.0. It asks for the source to be credited, as above,
and that processed data not be presented as if MLIT had made it - so, plainly: these tables are
PLATEAU data converted by Pacific Spatial Solutions and reorganised by this collection's loader,
not a product of MLIT. (The 3D models themselves are copyright of the municipalities that
commissioned them.)
