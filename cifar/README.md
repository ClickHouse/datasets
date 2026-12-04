# cifar — CIFAR-10 and CIFAR-100, 120,000 labelled tiny images, pixels included

The two small-image benchmarks that a decade of convolutional networks was measured on. Each is
60,000 colour photographs of 32 × 32 pixels, labelled by hand, drawn from the 80 Million Tiny
Images collection: CIFAR-10 in ten classes of 6,000, CIFAR-100 in a hundred classes of 600 that
also group into twenty superclasses. Every image is in its row as raw, uncompressed pixels, so
ClickHouse can compute with them and draw them without a decoder.

- Source: [cs.toronto.edu/~kriz/cifar.html](https://www.cs.toronto.edu/~kriz/cifar.html), the
  "binary version" of each — `cifar-10-binary.tar.gz` and `cifar-100-binary.tar.gz`
- Paper: Alex Krizhevsky, *Learning Multiple Layers of Features from Tiny Images*, technical
  report, University of Toronto, 2009 — the reference the page asks papers to cite
- License: **none stated**. The page gives no terms of use beyond the request to cite the report.
  The datasets are redistributed as a matter of course — torchvision, TensorFlow Datasets, Keras
  and the Hugging Face hub all ship them — and they are here on the same footing. The images
  themselves were collected from the web for the Tiny Images project, and their copyright stays
  with whoever holds it.
- Size: 120,000 images, 352 MiB of pixels

## Tables

| Table | Rows | Description |
|---|---|---|
| `cifar10` | 60,000 | one image: split, source batch and record number, the class, the 3,072 pixel bytes |
| `cifar100` | 60,000 | one image: split, record number, the fine class and its superclass, the 3,072 pixel bytes |

## The image is in the row, uncompressed

`pixels` is the 3,072 bytes of the source record, untouched. The layout is **planar**: the 1,024
red values first, then the 1,024 green, then the 1,024 blue, and each plane is row-major over
32 × 32. Channel `c` (0 red, 1 green, 2 blue) of the pixel at column `x`, row `y` is byte
`c * 1024 + y * 32 + x`, counting from 0.

```sql
-- The whole image as an array in one step, and each channel a slice of it. Avoid substring()
-- per pixel inside a lambda: the string is copied once per element.
SELECT label_name, reinterpret(pixels, 'Array(UInt8)') AS p, arraySlice(p, 1, 1024) AS red
FROM datasets.cifar10 WHERE split = 'test' AND id = 0
```

[`svhn`](../svhn/README.md) stores its pixels the same way, so the queries here work on it too.

## Rows map back to the source

`id` is the image's position in its split, in the order the source ships it — for CIFAR-10 the
five training batches laid end to end — which is the index torchvision, TensorFlow Datasets and
Keras use: `train[id]` in any of them is this row. CIFAR-10 also keeps the file and the record
within it as `batch` (`data_batch_1` to `data_batch_5`, `test_batch`) and `batch_index`.

The label numbers are the source's own. CIFAR-10's ten run airplane, automobile, bird, cat, deer,
dog, frog, horse, ship, truck; CIFAR-100's fine `label` (0-99) and `coarse_label` (0-19) each index
an alphabetical name file. Both datasets are balanced exactly — 5,000 training and 1,000 test
images per CIFAR-10 class, 500 and 100 per CIFAR-100 class — which is a property of how they were
built, not a coincidence of sampling.

## The pixels answer questions on their own

Because the planes are contiguous, a channel is a slice and a class average is one aggregate.
[`queries/03`](queries/03_the_colour_of_each_class.sql) averages each colour plane over each
CIFAR-10 class and finds the background in the labels: airplanes and ships are the only classes
with more blue than red — sky and water, by 16 points — while frogs and deer, photographed against
earth and undergrowth, are the least blue of all.

| class | red | green | blue | blue − red |
|---|---:|---:|---:|---:|
| airplane | 134.4 | 143.4 | 150.9 | 16.5 |
| ship | 125.2 | 133.9 | 141.4 | 16.2 |
| truck | 127.4 | 124.0 | 122.2 | −5.2 |
| automobile | 120.1 | 115.9 | 114.1 | −6.0 |
| bird | 124.8 | 125.5 | 108.3 | −16.5 |
| cat | 126.3 | 116.3 | 106.0 | −20.3 |
| dog | 127.9 | 118.9 | 106.6 | −21.3 |
| horse | 128.1 | 122.5 | 106.7 | −21.4 |
| deer | 120.0 | 118.4 | 96.1 | −23.9 |
| frog | 120.1 | 112.0 | 88.1 | −32.0 |

## CIFAR-100 holds 26 identical pairs, 17 of them labelled twice

Hashing `pixels` finds exact copies without decoding anything
([`queries/07`](queries/07_identical_images.sql)). CIFAR-10 has none. CIFAR-100 has **26 pairs of
byte-identical images**:

- **10 pairs straddle the split**, one copy in train and one in test, so those test images have
  been seen in training;
- **17 pairs disagree on the label** — eight seal/otter, four baby/girl, two snake/worm, and one
  each of willow tree/oak tree, mouse/shrew, spider/crab and whale/shark — so the same picture is
  scored right under one label and wrong under the other, whatever a model answers;
- the 9 pairs that agree are all `aquarium_fish`.

These are only the exact copies. Audits that look for near-duplicates — ciFAIR is the best known —
find many more between the splits of both datasets.

## Rendering with `FORMAT PNG`

ClickHouse draws the images itself: `FORMAT PNG` takes columns `x`, `y` and `r`, `g`, `b`, and
`output_format_image_width` / `_height` size the canvas. Every image below is the output of the
query beside it, run as it stands:

```bash
clickhouse client --database datasets --queries-file cifar/queries/04_render_one_image.sql      --format PNG > test-0.png
clickhouse client --database datasets --queries-file cifar/queries/05_contact_sheet.sql         --format PNG > sheet.png
clickhouse client --database datasets --queries-file cifar/queries/06_cifar100_contact_sheet.sql --format PNG > sheet100.png
```

| CIFAR-10 test image 0, a cat, drawn 8× ([`04`](queries/04_render_one_image.sql)) |
|---|
| ![CIFAR-10 test image 0](images/test-0.png) |

CIFAR-10, 96 test images per class, three rows to a class — airplane, automobile, bird, cat, deer,
dog, frog, horse, ship, truck from the top ([`05`](queries/05_contact_sheet.sql)). The sky behind
the airplanes and the water under the ships are as visible as the table above says:

![CIFAR-10 contact sheet](images/contact-sheet.png)

CIFAR-100, all hundred classes in label order, nine test images each — apple at the top left, worm
at the bottom right ([`06`](queries/06_cifar100_contact_sheet.sql)):

![CIFAR-100 contact sheet](images/cifar100-contact-sheet.png)

The trick in all three is the same: one `reinterpret` turns `pixels` into an array while the image
is still one row, three `arraySlice`s are the channels, and only those arrays are unnested. An
`ARRAY JOIN` with `pixels` itself in scope would copy the string once per output pixel.

## Queries

| # | Query |
|---|---|
| 01 | [What is loaded](queries/01_what_is_loaded.sql) |
| 02 | [CIFAR-100's superclasses and their fine classes](queries/02_superclasses.sql) |
| 03 | [The average colour of each CIFAR-10 class](queries/03_the_colour_of_each_class.sql) |
| 04 | [Render one image](queries/04_render_one_image.sql) — `FORMAT PNG` |
| 05 | [CIFAR-10 contact sheet](queries/05_contact_sheet.sql) — `FORMAT PNG` |
| 06 | [CIFAR-100 contact sheet](queries/06_cifar100_contact_sheet.sql) — `FORMAT PNG` |
| 07 | [Identical images in CIFAR-100, and their labels](queries/07_identical_images.sql) |

## Scripts

- `populate/run.sh` — downloads both tarballs (resuming; the server is slow, about 150 KB/s on
  2026-12-03, and each file is checked against the MD5 torchvision pins), converts each with
  [`convert.py`](convert.py) straight from the tarball, and loads it into a staging table that
  replaces the live one only when it holds exactly 60,000 rows. A rerun rebuilds the same tables.
- `monitor/run.sh` — counts per split and per class, ids without gaps, every image 3,072 bytes
  and none blank, the batch layout of CIFAR-10, and CIFAR-100's hierarchy of twenty superclasses
  of five.
