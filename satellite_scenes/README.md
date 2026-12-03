# Satellite scenes — every Sentinel-2, Landsat and Sentinel-1 image of Earth, as a catalog

Where and when every public Sentinel-2, Landsat and Sentinel-1 image of the planet was taken, how
cloudy it was, and the URL of every band file: 62 million scenes from 1982 to last week. These are
the archives [watched.earth](https://www.watched.earth)
([source](https://github.com/dev-Armaan/satellites)) searches to answer "what photographed this
place this week" - the same catalogs, as tables, all of them at once rather than one place at a
time.

- Source: [Microsoft Planetary Computer](https://planetarycomputer.microsoft.com)'s GeoParquet
  exports of its STAC API (`pcstacitems/items/<collection>.parquet/`), one file per month
- Coverage: global; Landsat from 1982, Sentinel-1 from 2014, Sentinel-2 from 2015
- Updates: weekly, on Tuesday morning after Planetary Computer's Monday export
- Size: 62,142,621 scenes in 19.7 GiB (2026-11-28); Sentinel-2 is 15.0 GiB of it
- License: per collection, see [License and attribution](#license-and-attribution); all of it is
  free to use and redistribute with attribution

## Tables

| Table | Rows | Description |
|---|---|---|
| `satellite_scenes_sentinel2_l2a` | 45,212,701 | one Sentinel-2 granule: a 110 km MGRS tile at one overpass, 10 m optical, surface reflectance |
| `satellite_scenes_landsat_c2_l2` | 10,075,430 | one Landsat scene: a ~185 km WRS-2 frame, 30 m optical and thermal, surface reflectance and temperature |
| `satellite_scenes_sentinel1_grd` | 3,844,166 | one Sentinel-1 radar slice, as ESA distributes it (Ground Range Detected) |
| `satellite_scenes_sentinel1_rtc` | 3,010,324 | the same radar, terrain corrected onto a 10 m UTM grid |
| `satellite_scenes_files` | ~476 | the load ledger: one row per export file loaded |

## A catalog, not the pixels

Each row is the STAC item for one scene: its footprint, time, platform, orbit, cloud statistics
and processing metadata, and in `assets` a map from asset key to the URL of each file - the bands
as Cloud Optimized GeoTIFFs, the cloud mask, the metadata XML, a preview. The pixels stay where
they are, on Azure Blob Storage; together they are petabytes.

To read a band file, append a SAS token to its URL. Planetary Computer gives one to anyone, per
collection, valid for 45 minutes:

```bash
token=$(curl -s https://planetarycomputer.microsoft.com/api/sas/v1/token/sentinel-2-l2a | jq -r .token)
gdalinfo "/vsicurl/${href}?${token}"
```

Checked on 2026-11-27 with the newest scene of each table: unsigned, every band file answers
409; signed with the anonymous token, 206. Planetary Computer's description of the RTC
collection says its token needs a (free) account - the anonymous one worked anyway, but that
is the collection where it may stop working.

`assets['rendered_preview']` and `assets['tilejson']` are Planetary Computer's own rendering
API and need no token: the preview is a PNG of the whole scene.

## Finding the scenes over a place

The footprint is a `MultiPolygon` in longitude/latitude; the bbox is in `west`, `south`, `east`,
`north`. The fast way to ask "which scenes contain this point" is both - the bbox to skip
most of the table (each bbox column has a minmax index), then the footprint to be exact:

```sql
WITH 55.139 AS lon, 25.1124 AS lat
SELECT datetime, platform, round(cloud_cover, 1) AS cloud_cover, id
FROM datasets.satellite_scenes_sentinel2_l2a
WHERE west <= lon AND east >= lon AND south <= lat AND north >= lat
  AND arrayExists(p -> pointInPolygon((lon, lat), p[1]), footprint)
ORDER BY datetime DESC LIMIT 10;
```

The bbox alone is not enough. A Sentinel-1 swath is a long, tilted strip whose bbox is mostly
empty, and a Sentinel-2 tile at the edge of a swath is a sliver of its square.

Near the antimeridian the collections disagree on longitude, and the tables keep what each
published. Sentinel-2, Landsat and RTC footprints there are **unwrapped**: a scene straddling
180° runs from 178 to 183, not from 178 to -177 (Landsat goes as far as ±540 over Antarctica).
Sentinel-1 GRD instead splits the footprint into a two-polygon MultiPolygon and writes the bbox
the STAC way, with `west > east` (9,663 scenes). A query for a point within a few degrees of
180° should therefore also try `lon + 360` and `lon - 360`, and should not use the bbox
prefilter on GRD rows where `west > east`.

Each table is also sorted by the archive's own spatial key, which is the fastest of all when you
know it: `mgrs_tile` for Sentinel-2, `(wrs_path, wrs_row)` for Landsat, and the track
(`relative_orbit`, `orbit_state`) for Sentinel-1.

## One place, many rows per pass

Sentinel-2's tiles overlap their neighbours, and successive Sentinel-1 slices and Landsat rows
overlap along the track, so a single pass is often two or more rows for one place. Count passes
with `uniqExact(toStartOfMinute(datetime), platform)` or the datatake/orbit columns, not with
`count()`.

And a bbox hit is not a footprint hit. Over four cities, the share of Sentinel-1 GRD scenes
whose bbox contains the point but whose footprint does not was 0.1% (Dubai), 19% (Paris), 22%
(New York) and 40% (Tokyo).

## Cloud cover is per scene, not per place

`cloud_cover` is the fraction of the whole scene the processor classed as cloud - 110 km for
Sentinel-2, 185 km for Landsat. A scene that is 60% cloud may be clear over your place, and one at
5% may have its one cloud exactly there. watched.earth reads each image's cloud mask at the
place itself (the `SCL` asset for Sentinel-2, `qa_pixel` for Landsat); this catalog lets you choose
which images are worth that read.

For Sentinel-2 the table also carries the rest of the scene classification summary
(`vegetation_percentage`, `water_percentage`, `snow_ice_percentage`, `cloud_shadow_percentage`
...), and `nodata_pixel_percentage`, which matters as much as the cloud: a tile at the edge of
the swath is mostly empty, and its cloud cover describes the sliver that is not.
`dark_features_percentage` is null for about 11 million recent scenes, because ESA's
processor stopped reporting it.

## How the archive is kept current

Planetary Computer exports each collection to GeoParquet weekly, one file per month, and writes a
new file for a month whenever scenes are added to it, leaving the old one in place: one month can
have a dozen files, each a superset of the one before. The loader takes the newest file of every
month, and when a newer one appears it loads it and deletes the rows of the old one, so a scene
that Planetary Computer withdraws is withdrawn here too. The ledger, `satellite_scenes_files`,
lists exactly the files whose rows are in the tables, and the monitor checks that its counts add
up.

Planetary Computer exports between Monday 17:00 and Tuesday 03:00 UTC, and the update runs on
Tuesday morning, so the tables are at most a week behind the STAC API - which is itself hours
to days behind the satellites. A file is known by its name; when Planetary Computer rewrites
the whole export under the same names (it did on 2026-11-23), nothing is reloaded.

Every Parquet file is described before it is read and only the columns it has are selected, a
missing one becoming NULL or an empty array rather than a plausible zero. Two quirks of the
source survive into the tables: early Sentinel-1A scenes give the international designator
as `0000-000A`, and twelve stripmap slices of 2014-06-15, from before Sentinel-1A reached its
operational orbit, have relative orbit 5087. And neither Sentinel-1 table holds a Sentinel-1A scene after
2026-06-29, while 1C and 1D continue. One is smoothed over: Sentinel-1 `platform` is
upper-cased, because the source switched from `SENTINEL-1A` to `sentinel-1a` during 2025.

## License and attribution

| Table | Data | Terms | Attribution |
|---|---|---|---|
| `satellite_scenes_sentinel2_l2a`, `satellite_scenes_sentinel1_grd` | Copernicus Sentinel data, ESA | [Copernicus Sentinel data terms](https://scihub.copernicus.eu/twiki/pub/SciHubWebPortal/TermsConditions/Sentinel_Data_Terms_and_Conditions.pdf): free, full and open | "Contains modified Copernicus Sentinel data [year]" |
| `satellite_scenes_landsat_c2_l2` | USGS / NASA Landsat | Public domain | "Landsat data courtesy of the U.S. Geological Survey" |
| `satellite_scenes_sentinel1_rtc` | Catalyst / Microsoft, from Copernicus Sentinel-1 | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Catalyst, Microsoft Planetary Computer, and Copernicus as above |

The catalogs come from Microsoft Planetary Computer; please credit it as well.

## What else watched.earth uses, and where it is

| Source | In this collection |
|---|---|
| CelesTrak orbital elements (the pass prediction) | [`celestrak`](../celestrak/) |
| GeoNames places (the place search) | [`geonames`](../geonames/) |
| OpenStreetMap, via Photon and Nominatim (the geocoder) | [`osm`](../osm/) holds the nodes |
| Element 84 Earth Search, `sentinel-2-c1-l2a` (its fallback Sentinel-2 search) | not added: the same Sentinel-2 scenes in ESA's Collection-1 reprocessing, and Earth Search has no bulk export - it would mean paging its search API through ~45 million items |
| NASA GIBS daily mosaics (VIIRS, MODIS, GOES, Himawari) | not added: tiled JPEG/PNG imagery, not a catalog; see below |
| EUMETSAT Meteosat frames (EUMETView WMS) | not added: rendered images served on request, not an archive |

GIBS and EUMETView are image services. A daily global mosaic has no per-scene record to catalog,
and the pixels come compressed (JPEG/PNG), which is the case this collection's raster datasets
leave out: ClickHouse cannot decode them on input, so a blob of one is opaque to SQL. The GOES
lightning mapper, which is tabular, is [`goes_glm`](../goes_glm/).

## Example queries

See [`queries/`](queries/).
