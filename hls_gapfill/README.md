# hls_gapfill — satellite imagery with holes in it, and the answer underneath

A cloud is not a nuisance in satellite imagery; it is most of the imagery. This dataset is the
benchmark for putting back what the cloud hid: 7,851 squares of the United States photographed
three times during 2022, each with the dates it was taken, and 20,048 real cloud shapes to lay
over them. For the validation set the holes are already punched, so every model is scored
against the same damage.

- Source: the [Source Cooperative mirror](https://source.coop/clarkcga/hls-multi-temporal-cloud-gap-imputation)
  of Multi-Temporal Cloud Gap Imputation With HLS Data Across CONUS (Godwin, Li & Alemohammad,
  2024), [Clark University CGA](https://www.clarku.edu/cga/), funded by NASA
- License: CC-BY-4.0 · [doi:10.5281/zenodo.11281740](https://doi.org/10.5281/zenodo.11281740) ·
  [the paper](https://arxiv.org/abs/2404.19609)
- Size: 7,851 chips and 20,048 cloud masks, 16.9 GiB

## Tables

| Table | Rows | Description |
|---|---|---|
| `hls_gapfill_chips` | 7,851 | one chip: 18-band imagery, its three acquisition dates, and for the validation set a masked copy |
| `hls_gapfill_cloud_masks` | 20,048 | one real cloud shape, 224×224 binary, with the fraction it covers |

## The source misfiles its validation set, and this table does not

Sort the 1,621 validation chip ids. The file named `v[i]` holds the imagery of `v[i+1]` — for
**1,619 of 1,619 consecutive pairs**, ground truth and masked copy alike. Three independent
things say the raster is right and the filename is wrong:

- the GeoTIFF's own tie point lands exactly on the next chip's cell of the authors' 6,720 m grid;
- the source's catalogue publishes `chip_x`/`chip_y` separately from the rasters, and they agree
  with the tie point to within a pixel;
- the file named `chip_031_111` is **byte-for-byte** [`hls_crops`](../hls_crops/)'s
  `chip_032_079`, and `hls_crops` has no `chip_031_111` at all.

So `chip_id` here is **derived from the tie point, never from the filename**. That is correct for
the 6,231 training chips, where the two agree, and correct for the 1,620 validation ones, where
they do not — and it stays correct if the source is ever fixed, which a hardcoded shift would
not. The published name is kept in `source_filename`:

```sql
SELECT source_filename AS published_as, chip_id AS actually_is, round(lat, 4), round(lon, 4)
FROM datasets.hls_gapfill_chips WHERE source_filename != chip_id ORDER BY source_filename LIMIT 5
```

Two consequences follow from the shift. `chip_002_060`'s imagery is **not in this dataset at
all** — it was the first validation id, and its slot was taken by the second. And
`chip_421_329`, which the source's own catalogue lists with no file, *is* here: its imagery was
published under the name before it.

## Three dates, and they are different for every chip

The eighteen bands are six bands — B02, B03, B04, B8A, B11, B12 — seen three times, so bands 1–6
are `image_dates[1]`, 7–12 are `[2]` and 13–18 are `[3]`. Surface reflectance scaled by 10,000.

**"Time step 2" is not a date.** The authors took the clearest scene available early, mid and
late in 2022, between one and 200 days apart, chip by chip. Two chips' second observations can
be four months apart. A model that treats the three as a fixed cadence is learning something
that is not there; `dateDiff` is a feature, not a constant.

```sql
SELECT toMonth(image_dates[1]) AS m, count(),
       round(avg(dateDiff('day', image_dates[1], image_dates[3]))) AS avg_span_days
FROM datasets.hls_gapfill_chips GROUP BY m ORDER BY m
```

## This is where `hls_crops`' missing dates live

[`hls_crops`](../hls_crops/) is the same group, the same grid and the same chip ids, with a crop
label for every pixel and **no acquisition dates**. This dataset has the dates and no labels.
3,845 of `hls_crops`' 3,854 chips are here too, and **3,841 of those are byte-for-byte the
same GeoTIFF** — the four that differ are cells where the two papers picked different scenes.
(The 3,846th would be `chip_002_060`, whose imagery the shift above removed from this dataset.)

```sql
SELECT k.name, count(), round(avg(dateDiff('day', g.image_dates[1], g.image_dates[3]))) AS days
FROM datasets.hls_gapfill_chips AS g
INNER JOIN datasets.hls_crops AS c USING (chip_id)
INNER JOIN datasets.hls_crops_classes AS k ON k.value = c.dominant_class
GROUP BY k.name ORDER BY count() DESC
```

## The task, as a picture

`FORMAT PNG` draws straight out of the stored rasters — `output_format_image_width`/`_height`
set the canvas, and the channels are built as arrays while the blob is still one row, so the
1.8 MB image is never unnested.

```bash
clickhouse client --database datasets --queries-file hls_gapfill/queries/06_the_gap_and_the_truth.sql      > gap.png
clickhouse client --database datasets --queries-file hls_gapfill/queries/07_make_a_training_example.sql    > example.png
```

![three dates, truth above and gap below](images/gap-and-truth.png)

`chip_027_083` across its three dates — 26 June, 15 August and 24 September 2022. Top row as the
satellite saw it, bottom row as the benchmark hands it to you. Two of the three dates are gone
under cloud and one is untouched; the model has to reconstruct the black from the clear date and
from what the land was doing either side of it. The validation set covers all seven non-empty
combinations of the three dates in equal proportion, so sometimes you get two clear looks and
sometimes none.

![a clear chip and the same chip with a cloud over it](images/training-example.png)

Only the validation chips come pre-masked. For training you pair any of the 6,231 clear chips
with any of the 20,048 cloud shapes yourself — which, with both in the same database, is a join
and a picture. Left is `chip_022_126` on 29 August 2022; right is the same scene under a cloud
observed elsewhere in the country - this one covers 34% of the frame.

## The cloud masks are skewed, deliberately and asymmetrically

`bin` is the source's own decile of coverage. The validation masks were **equalised** across the
ten bins; the training masks were left as the sky produced them, and the sky is bimodal — **30%
of the published masks blank 90% of the chip or more**, against 11% that blank under 10%, with
a median of 0.57.

So training is weighted towards the hard end and the equalised validation set is not. Train on
the raw distribution and your validation score flatters you, because validation asks about
near-total cover a third as often as training does. The source warns about exactly this and
leaves the balancing to you.

| bin | masks | share |
|---|---|---|
| 0.01–0.1 | 2,305 | 11.5% |
| 0.1–0.5 | 6,721 | 33.5% |
| 0.5–0.9 | 4,999 | 24.9% |
| **0.9–1.0** | **6,023** | **30.0%** |

Only the training masks were published — the 1,600 validation ones are in the catalogue with no
files behind them, and are not in this table.

**The number in a mask's name is not a time step.** It runs 0 to 5 and only distinguishes masks
drawn from the same grid cell. `variant` holds it under a name that cannot be misread.

## No TIFF decoder is involved

All three rasters are uncompressed:

| | header | then |
|---|---|---|
| `image`, `masked_image` | 1,838 bytes | 903,168 little-endian `Int16`, pixel-interleaved |
| `mask` | 412 bytes | 50,176 `UInt8`, 0 or 1 |

```sql
WITH reinterpret(substring(image, 1839), 'Array(Int16)') AS samples
SELECT arrayMap(b -> samples[(112 * 224 + 112) * 18 + b], range(1, 19))
FROM datasets.hls_gapfill_chips WHERE chip_id = 'chip_027_083'
```

**Use `reinterpret`, not `substring` per pixel.** `arrayMap(p -> reinterpretAsInt16(substring(
image, ...)), range(50176))` reads correctly and cannot run: a `String` column inside a lambda
is replicated once per array element, which here is 1.49 TiB.

## Where the source's own counts are off

| | README says | there are |
|---|---|---|
| chips | 7,852 | 7,851 — one catalogue row has no file under its own name |
| validation chips | 1,621 | 1,620 |
| cloud masks | 20,042 | 20,048 |

The loader counts what the mirror lists, group by group, and refuses a group that does not
match.

## Loading

```
hls_gapfill/populate/run.sh      # about 90 minutes
```

The cloud masks go first — 1 GB against the chips' 16 GB, so a broken run shows up in minutes
rather than in an hour. A two-digit prefix of the grid row is the unit of work: 34 groups of
masks and 42 of chips, each counted against the mirror and independently resumable.

## See also

- [`hls_crops`](../hls_crops/) — the same grid and mostly the same chips, labelled per pixel with crop type
- [`eurosat`](../eurosat/) — 27,000 Sentinel-2 patches with one land-use label each
- [`goes_glm`](../goes_glm/) — lightning from above the clouds these masks are made of
