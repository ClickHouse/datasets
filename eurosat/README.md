# eurosat — 27,000 labelled satellite patches, imagery included

The standard benchmark for land-use classification from satellite imagery, with the pictures in
the table rather than a link to them. Each row is one 64×64 pixel patch of Sentinel-2 at 10 m
resolution, all thirteen bands, and the land-use class a human assigned to it.

- Source: the [Source Cooperative mirror](https://source.coop/nlebovits/eurosat-ms) of
  [EuroSAT](https://github.com/phelber/EuroSAT) (Helber et al., 2019)
- License: CC BY 4.0
- Size: 27,000 patches, 2.70 GiB of imagery

## Tables

| Table | Rows | Description |
|---|---|---|
| `eurosat` | 27,000 | one patch: the GeoTIFF, its land-use label, position and per-band statistics |

## The image is in the row

`image` is a cloud-optimized GeoTIFF of about 107 KB — uint16, thirteen bands, in the UTM
projection the Sentinel-2 tile was delivered in. So **`crs` differs between rows and is not
WGS 84**; `lat` and `lon` are the patch centre in degrees, computed from the STAC bounding box,
and are what you should join or map on.

```sql
-- Pull one patch out and write it to a file.
SELECT image FROM datasets.eurosat WHERE id = 'forest-1' INTO OUTFILE 'forest-1.tif' FORMAT RawBLOB
```

## Most questions never need to decode it

The per-band statistics come precomputed, which is what makes this table useful on its own:
`band_mean[4]` is the mean of band 4 over the patch's 4,096 pixels. The five arrays are
parallel and thirteen long, in Sentinel-2 band order — B01 coastal aerosol through B12 SWIR,
with B08A ninth.

```sql
-- Vegetation is bright in the near infrared and dark in the red. This separates the classes
-- without opening a single image.
SELECT label, round(avg(band_mean[8]) / avg(band_mean[4]), 2) AS nir_over_red
FROM datasets.eurosat GROUP BY label ORDER BY nir_over_red DESC
```

## The classes are not balanced

It is a natural assumption and it is wrong: the ten labels split 3,000 / 2,500 / 2,000, not
2,700 each. The loader asks the mirror how many patches a class has rather than assuming, and
the first version of it rejected every class for arriving at the "wrong" count.

| 3,000 | 2,500 | 2,000 |
|---|---|---|
| annual-crop, forest, herbaceous-vegetation, residential, sea-lake | highway, industrial, permanent-crop, river | pasture |

## Loading

```
eurosat/populate/run.sh      # about 20 minutes
```

The mirror lays each patch out as `<class>/<class>-N/data.tif` beside `<class>-N.json`, so the
imagery and the metadata are two separate reads joined on the tile directory — ClickHouse
fetches both straight from object storage with its own parallelism, the blobs as `RawBLOB` and
the STAC as `JSONAsString`, with `_path` tying them together. 27,000 patches means 54,000
objects; curling them one at a time would take most of an hour.

The join key is taken from the path rather than from the JSON, so a patch whose metadata is
malformed is dropped by the join instead of arriving mislabelled.

## See also

- [`microsoft_buildings`](../microsoft_buildings/) — what gets extracted from imagery like this at scale
- [`eubucco`](../eubucco/) — European buildings with attributes, the same continent from the ground up
