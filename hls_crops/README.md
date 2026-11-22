# hls_crops — satellite imagery with the right answer attached

3,854 squares of the United States, each 224×224 pixels at 30 m, photographed three times
during the 2022 growing season in six spectral bands — and beside each one, the USDA's
judgement of what was growing in every single pixel. Both rasters are in the row.

- Source: the [Source Cooperative mirror](https://source.coop/clarkcga/multi-temporal-crop-classification)
  of HLS Multi Temporal Crop Classification (Cecil, Kordi, Li, Khallaghi & Alemohammad, 2023),
  [Clark University CGA](https://github.com/ClarkCGA), funded by NASA
- License: CC-BY-4.0 · [doi:10.57967/hf/0955](https://doi.org/10.57967/hf/0955)
- Size: 3,854 chips, 6.5 GiB of imagery and 192 MiB of labels

## Tables

| Table | Rows | Description |
|---|---|---|
| `hls_crops` | 3,854 | one chip: the 18-band image, its per-pixel crop mask, position, band statistics and class counts |
| `hls_crops_classes` | 14 | the crop and land-cover classes, with a palette |

## Eighteen bands is six bands seen three times

Blue, green, red, narrow near-infrared and two shortwave infrared — HLS S30's B02, B03, B04,
B8A, B11, B12 — repeated for an early, a middle and a late observation. Bands 1–6 are the first
date, 7–12 the second, 13–18 the third, so band 4, 10 and 16 are the same near-infrared band
three times. Values are surface reflectance scaled by 10,000.

**The three dates are not published** *by this dataset* — but they are published by its sibling.
The source says only that each was the clearest scene available between March and September
2022, and they differ from chip to chip, so the sequence gives you an order and not a rate.
[`hls_gapfill`](../hls_gapfill/) is the same group on the same grid, and it *does* carry the
dates: 3,845 of the 3,854 chips here are there too, joinable on `chip_id`, and 3,841 of those
are byte-for-byte the same GeoTIFF.

```sql
SELECT c.chip_id, g.image_dates, c.dominant_class
FROM datasets.hls_crops AS c INNER JOIN datasets.hls_gapfill_chips AS g USING (chip_id)
```

## Most questions never need to decode anything

The mask comes pre-counted. `class_pixels[v + 1]` is how many of a chip's 50,176 pixels carry
class `v`, so the area of every crop in the collection is one pass over an array column:

```sql
SELECT c.name, round(sum(h.class_pixels[c.value + 1]) * 0.09) AS hectares
FROM datasets.hls_crops AS h CROSS JOIN datasets.hls_crops_classes AS c
GROUP BY c.name ORDER BY hectares DESC
```

The imagery comes pre-summarised the same way: `band_mean[4]` is the mean of band 4 over the
chip, and the arrays are eighteen long and parallel to `band_names`.

```sql
-- Chips turn greener through the season the more of them is corn. Bands 3 and 4 are the red and
-- near infrared of the first observation, 15 and 16 the same pair at the third.
SELECT round(class_pixels[4] / 50176, 1) AS corn_fraction, count() AS chips,
       round(avg((band_mean[16] - band_mean[15]) / (band_mean[16] + band_mean[15]))
           - avg((band_mean[4]  - band_mean[3])  / (band_mean[4]  + band_mean[3])), 3) AS greening
FROM datasets.hls_crops GROUP BY corn_fraction ORDER BY corn_fraction
```

**But do not average `band_mean` by `dominant_class`.** It is the obvious move and it is wrong:
no chip here is a monoculture. The median chip's commonest class covers 26% of its ground and
exactly one of the 3,854 reaches 70%, so a chip-wide mean grouped by its dominant label
describes mixed farmland fourteen slightly different ways. The mask gives a label for every
pixel, so the honest version joins pixel to pixel — `queries/04` does, and gets this:

| class | ndvi early | ndvi mid | ndvi late | greening |
|---|---|---|---|---|
| Forest | 0.524 | 0.816 | 0.827 | +0.302 |
| Soybeans | 0.337 | 0.489 | 0.620 | +0.283 |
| Corn | 0.337 | 0.595 | 0.613 | +0.277 |
| Open Water | −0.049 | 0.183 | 0.171 | +0.221 |
| **Winter Wheat** | 0.414 | 0.393 | 0.314 | **−0.100** |

Corn and soybeans start on near-bare ground and close over. Water is the only class that starts
negative, because water absorbs infrared. And winter wheat is the only class that goes
*backwards* — it is sown in autumn, green by spring and cut in midsummer, so it browns while
everything around it is still greening.

## Rendering it with `FORMAT PNG`

ClickHouse draws these itself. `FORMAT PNG` takes columns named `x`, `y` and `r`, `g`, `b` — or
`v` for greyscale, `a` for alpha, `t` for an animation frame — and `output_format_image_width`
and `..._height` set the canvas, which here is 896 × 896: exactly four screen pixels per 30 m
ground pixel, so nothing is cropped and nothing is left black.

```bash
clickhouse client --database datasets --queries-file hls_crops/queries/06_render_one_chip.sql           > chip.png
clickhouse client --database datasets --queries-file hls_crops/queries/07_render_its_labels.sql         > mask.png
clickhouse client --database datasets --queries-file hls_crops/queries/08_the_season_as_an_animation.sql > season.png
clickhouse client --database datasets --queries-file hls_crops/queries/09_contact_sheet.sql             > sheet.png
```

Every image below is the output of one of those queries, run exactly as it stands.

| The imagery (`06`) | The labels (`07`) |
|---|---|
| ![chip_003_062 in true colour](images/chip-true-colour.png) | ![the same chip's crop labels](images/chip-labels.png) |

`chip_003_062`, 6.72 km square of farmland outside Lynden, Washington. Put the two side by side
and they line up pixel for pixel: the Nooksack River across the top, the lake at the left edge,
the grid of section roads, every field boundary. That correspondence is the entire dataset —
the picture and the answer, on the same grid, in the same row. Yellow is corn, pale green is
natural vegetation, dark green forest, grey developed or barren, blue water.

![the same chip across the 2022 season](images/season.png)

The same chip three times, as a three-frame animation — the eighteen bands are six bands at
three dates, so an animation is just a `t` column. Bare soil in the first frame greens over and
some of it comes back; the forest in the corners never moves.

![sixty-four chips, west to east](images/contact-sheet.png)

Sixty-four chips on one sheet, every 60th in longitude order, read left to right and top to
bottom: centre-pivot irrigation circles on the high plains, dryland squares a mile on a side,
the braided Missouri and Mississippi, then the humid east.

**The sheet uses a fixed stretch and the single chip an adaptive one**, and the difference
matters. Dividing each band by its own mean flatters one chip and destroys the comparison
between chips — bare field and forest both come out mid-grey. Dividing every chip by the same
number (2,000, about 20% reflectance) makes the sheet a map: dry ground is tan, crops are green,
and the gradient across the page is real.

### No TIFF decoder is involved

ClickHouse cannot decode TIFF and does not need to here, because **both files are uncompressed**.
224 × 224 × 18 bands × 2 bytes is 1,806,336 and the images are 1,808,174, so 1,838 bytes of
header and then signed little-endian `Int16`, pixel-interleaved. The masks are 52,124 bytes
against 50,176 pixels: 1,948 bytes of header and then one byte each.

```sql
WITH reinterpret(substring(image, 1839), 'Array(Int16)') AS samples
SELECT arrayMap(b -> samples[(112 * 224 + 112) * 18 + b], range(1, 19))   -- the centre pixel
FROM datasets.hls_crops WHERE chip_id = 'chip_003_062'
```

**Use `reinterpret`, not `substring` per pixel.** The obvious spelling,
`arrayMap(p -> reinterpretAsInt16(substring(image, ...)), range(50176))`, reads correctly and
cannot run: a `String` column inside a lambda is replicated once per array element, so 50,176
pixels × 18 bands × a 1.8 MB blob asked the server for 1.49 TiB and was refused. `reinterpret`
converts the whole byte range in one step, and an `Array` column captured by a lambda is not
replicated. The same work then takes about 15 ms a chip, which is how the band statistics and
class counts in this table were computed in the first place.

The queries that draw pictures take the same care in a second place: the channel arrays are
built while `image` is still one row, and only those arrays reach the `ARRAY JOIN`. The blob is
never unnested.

## The mask's own colour table is wrong

The mask GeoTIFFs carry the USDA Crop Data Layer's original 256-entry palette, but these
fourteen classes are a *remapping* of CDL's hundred-odd categories and the palette was not
remapped with them. Open a mask in QGIS and it paints "Natural Vegetation" in CDL's corn yellow
and "Forest" in CDL's cotton red. The colours to use are in `hls_crops_classes`.

For the same reason, `value` here means nothing to a CDL raster and a CDL code means nothing
here. Class 0, "No Data", does not occur: the authors discarded every chip that contained it.

## It is a sample of a grid, not a map of the country

5,000 cells were drawn from a 6,720 m grid over the contiguous United States to be
representative of the Crop Data Layer, and 1,146 were then thrown away for cloud, cloud shadow
or missing pixels. So:

- `grid_row` and `grid_col` are sparse — a chip's neighbours are usually absent
- the surviving 3,854 are **biased towards clear skies**, which thins the humid east a second
  time, and no filter here can undo that
- the class proportions are the sample's, not the country's

The position is taken from the file rather than from the name. Each GeoTIFF carries a
ModelTiepoint giving its upper-left corner in EPSG:5070 (NAD83 / Conus Albers), and that is what
`albers_x`/`albers_y` hold; `lat`/`lon` are the chip centre, from inverting that projection in
SQL. The chip id encodes the same position through the grid — origin (−2356095, 3172605), cell
6720 m — and the monitor asserts the two agree on all 3,854 chips, which is also what would
catch the GeoTIFF header layout shifting under the fixed byte offsets.

## Loading

```
hls_crops/populate/run.sh      # about 25 minutes
```

The imagery, the labels and the split are three separate reads joined on the chip id —
recoverable from the filename for the two rasters and from the line itself for the split files.
ClickHouse fetches the 7,708 objects from object storage with its own parallelism; a curl loop
would take far longer and buy nothing.

A two-digit prefix of the grid row is the unit of work: one insert for all 3,854 chips would
hold 7 GB of blobs and their decoded band arrays at once, so `chip_NN*` splits it into 42
groups of at most 212, each counted against what the split files list for that group and each
independently resumable.

## See also

- [`hls_gapfill`](../hls_gapfill/) — the same grid and mostly the same chips, with the acquisition dates and real cloud shapes
- [`eurosat`](../eurosat/) — the same idea in Europe: 27,000 Sentinel-2 patches with one label each, rather than one per pixel
- [`usa_structures`](../usa_structures/) — 131 million building footprints over the same country
- [`nasa_firms`](../nasa_firms/) — active fire detections from the satellites that carry these sensors
