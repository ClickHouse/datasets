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

## Rendering the imagery with `FORMAT PNG`

ClickHouse can draw the patches itself. `FORMAT PNG` takes columns named `x`, `y` and `r`,
`g`, `b` — or `v` for greyscale, `a` for alpha — and paints them onto a fixed **1024 × 1024**
canvas, where `x` and `y` are literal pixel positions.

```bash
clickhouse client --database datasets --queries-file eurosat/queries/06_render_one_patch.sql --format PNG > forest-1.png
clickhouse client --database datasets --queries-file eurosat/queries/07_contact_sheet.sql   --format PNG > sheet.png
```

`06` draws one patch, scaled sixteen times to fill the canvas. `07` draws 256 of them as a
contact sheet — the arithmetic is tidy, because a 16 × 16 grid of 64 × 64 patches fills
1024 × 1024 exactly, with no scaling and nothing left over.

Every image below is output from those queries, run as they stand — except the false-colour
one, which is `06` with band 8 swapped into the red channel, the substitution its own comment
describes:

```bash
sed -e 's/stretched(4) AS r/stretched(8) AS r/' \
    -e 's/stretched(3) AS g/stretched(4) AS g/' \
    -e 's/stretched(2) AS b/stretched(3) AS b/' eurosat/queries/06_render_one_patch.sql \
  | clickhouse client --format PNG > forest-1-false-colour.png
```

| True colour (bands 4, 3, 2) | False colour infrared (8, 4, 3) |
|---|---|
| ![forest-1 in true colour](images/forest-1-true-colour.png) | ![forest-1 in false colour infrared](images/forest-1-false-colour.png) |

`forest-1`, one 640 m square of Sentinel-2. On the left it reads as what it is: canopy, a
darker drainage line running down the middle, a track across the bottom corner. On the right
the same patch with band 8 — near infrared — in the red channel, and the vegetation turns
scarlet. That is not a trick of the palette. Leaves reflect near infrared hard and visible red
hardly at all, so the gap between those two bands is the single most useful thing a
multispectral sensor measures, and `queries/02` computes NDVI from exactly that difference.

![a contact sheet of 256 EuroSAT patches](images/contact-sheet.png)

256 patches at once, ordered by label so the sheet opens on `annual-crop`: field boundaries,
the circles of centre-pivot irrigation, strip cropping on the slopes. The colours jump between
neighbouring tiles because each is stretched to its own `band_min`/`band_max` — the effect that
makes a single patch legible is the one that makes a grid of them incomparable.

### No TIFF decoder is involved

ClickHouse cannot decode TIFF, and does not need to here: **the files are uncompressed**.
64 × 64 × 13 bands × 2 bytes is 106,496 and the files are 107,244, so there are 748 bytes of
header and then the samples, pixel-interleaved. Sample `b` of pixel `(x, y)` is a
little-endian `UInt16` at

```
748 + (y * 64 + x) * 13 * 2 + (b - 1) * 2
```

which is a `substring` and a `reinterpretAsUInt16` away. Checked against the band statistics
the table also carries: reading band 1 that way across every pixel of `forest-1` gives a mean
of 1149.479 against the 1149.535 the source states, and all thirteen bands track.

### True colour, false colour, and the stretch

Bands 4, 3, 2 are Sentinel-2's red, green and blue. Put band 8 in the red channel instead and
you get the false-colour infrared image every remote sensing course opens with — vegetation
glows, because leaves reflect near infrared hard and visible red hardly at all.

Raw reflectance renders almost black, so the queries stretch each band using the patch's own
`band_min`/`band_max`. That is what makes the output look like a photograph — and it normalises
every patch to itself, which is **good for looking at one and misleading for comparing two**.
For colours that mean the same thing across patches, divide by a fixed value instead:

```sql
toUInt8(least(255, raw(b) * 255 / 3000))   -- a reasonable fixed Sentinel-2 stretch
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
