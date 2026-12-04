# svhn — 630,420 house-number digits from Street View, pixels included

The Street View House Numbers dataset: digits cut out of photographs of house numbers taken by
Google Street View, each resized to 32 × 32 colour pixels and labelled with the digit it shows.
It is the step up from MNIST that most image-classification papers of the early 2010s reported
on: real photographs, real fonts, real lighting, and neighbouring digits crowding the edges of
every crop.

- Source: [ufldl.stanford.edu/housenumbers](http://ufldl.stanford.edu/housenumbers/), "format 2:
  cropped digits" — `train_32x32.mat`, `test_32x32.mat` and `extra_32x32.mat`
- Paper: Yuval Netzer, Tao Wang, Adam Coates, Alessandro Bissacco, Bo Wu and Andrew Y. Ng,
  *Reading Digits in Natural Images with Unsupervised Feature Learning*, NIPS Workshop on Deep
  Learning and Unsupervised Feature Learning, 2011 — the reference the authors ask papers to cite
- License: **non-commercial use only**, as the dataset page states for both formats. It is in this
  collection under the same terms: you may use it for non-commercial purposes, and anything you
  redistribute carries the same restriction and the citation above.
- Size: 630,420 images, 1.8 GiB of pixels

## Tables

| Table | Rows | Description |
|---|---|---|
| `svhn` | 630,420 | one cropped digit: its split, its index in the source file, the digit, and the 3,072 pixel bytes |

| Split | Images | |
|---|---|---|
| `train` | 73,257 | the training set |
| `test` | 26,032 | the test set |
| `extra` | 531,131 | "somewhat less difficult samples, to use as extra training data" — nearly every published result trains on `train` + `extra` |

## The image is in the row, uncompressed

`pixels` is 3,072 bytes in the same layout as [`cifar10`](../cifar/README.md): **planar** — the
1,024 red values, then the 1,024 green, then the 1,024 blue — each plane row-major over 32 × 32.
Channel `c` (0 red, 1 green, 2 blue) of the pixel at column `x`, row `y` is byte
`c * 1024 + y * 32 + x`, counting from 0.

That is **not** the layout of the `.mat` files. They hold `X` as a 32 × 32 × 3 × N array in
MATLAB's order (row, column, channel, image); the loader transposes it to (image, channel, row,
column) so that one image is one contiguous run of bytes and the two collections can be read by
the same queries.

```sql
-- The whole image as an array, in one step. Don't call substring() per pixel inside a lambda:
-- the string is copied once per element.
SELECT reinterpret(pixels, 'Array(UInt8)') AS p, arraySlice(p, 1, 1024) AS red
FROM datasets.svhn WHERE split = 'test' AND id = 0
```

## Zero is 0, not 10

The source labels the digit zero **10** — a MATLAB habit, since its arrays start at 1. This table
stores the digit shown, so `label` runs 0 to 9. Code that wants the original numbering needs
`if(label = 0, 10, label)`. `id` is the image's 0-based position along the last axis of `X` in its
split's file, the index torchvision and TFDS use.

## The classes follow house numbers, not a uniform prior

A one is the commonest digit by far — 18.9% of `train` and 19.6% of `test` — and the counts fall
away with the digit, roughly as the leading-digit law predicts, because a short house number
starts with a small digit more often than a large one. A classifier that always answers 1 scores
about 19%, not 10% ([`queries/02`](queries/02_class_balance.sql)).

| label | train | test | extra |
|---:|---:|---:|---:|
| 0 | 4,948 | 1,744 | 45,550 |
| 1 | 13,861 | 5,099 | 90,560 |
| 2 | 10,585 | 4,149 | 74,740 |
| 3 | 8,497 | 2,882 | 60,765 |
| 4 | 7,458 | 2,523 | 50,633 |
| 5 | 6,882 | 2,384 | 53,490 |
| 6 | 5,727 | 1,977 | 41,582 |
| 7 | 5,595 | 2,019 | 43,997 |
| 8 | 5,045 | 1,660 | 35,358 |
| 9 | 4,659 | 1,595 | 34,456 |

## Two crops are stored twice

Hashing `pixels` finds two pairs of byte-identical images, each at neighbouring ids:
`extra` 32,324 and 32,325, both labelled 1, and `train` 25,235 and 25,236, labelled **9 and 4** —
one picture with two answers, so a model is marked wrong on one of them whatever it says.

```sql
SELECT groupArray((split, id)) AS copies, groupArray(label) AS labels
FROM datasets.svhn GROUP BY cityHash64(pixels) HAVING count() > 1
```

The same query on [`cifar100`](../cifar/README.md) finds 26 pairs.

## Rendering with `FORMAT PNG`

ClickHouse draws the images itself: `FORMAT PNG` takes columns `x`, `y` and `r`, `g`, `b` (or
`v` for greyscale), and the canvas size can be set with `output_format_image_width` and
`_height`. Every image below is the output of the query next to it, run as it stands:

```bash
clickhouse client --database datasets --queries-file svhn/queries/04_render_one_image.sql --format PNG > test-0.png
clickhouse client --database datasets --queries-file svhn/queries/05_contact_sheet.sql   --format PNG > sheet.png
clickhouse client --database datasets --queries-file svhn/queries/03_the_average_image.sql --format PNG > average.png
```

| `test` image 0, a 5 ([`04`](queries/04_render_one_image.sql)) | The first 1,024 test images ([`05`](queries/05_contact_sheet.sql)) |
|---|---|
| ![test image 0](images/test-0.png) | ![contact sheet](images/contact-sheet.png) |

The contact sheet is a 32 × 32 grid of 32 × 32 crops, so it fills the default 1024 × 1024 canvas
exactly. It shows what makes this harder than MNIST: light digits on dark plates and dark on
light, every colour of paint, blur, and — in most cells — the neighbours of the labelled digit
cut off at the left and right edges.

The average training image of each class, 0 to 9 ([`03`](queries/03_the_average_image.sql)):

![the average image of each digit](images/average-image.png)

`avgForEach` averages the pixel arrays position by position. Every digit's shape survives the
averaging — the crops are consistently centred — and so do the vertical smudges of the neighbours
on either side.

## Not included

Format 1 — the original variable-size photographs, with a bounding box per digit in an HDF5
`digitStruct.mat` — is not loaded. Its images are PNGs, which ClickHouse cannot decode, and its
boxes are what this table already is, cut out and resized.

## Queries

| # | Query |
|---|---|
| 01 | [What is loaded](queries/01_what_is_loaded.sql) |
| 02 | [The class balance, per split](queries/02_class_balance.sql) |
| 03 | [The average image of each digit](queries/03_the_average_image.sql) — `FORMAT PNG` |
| 04 | [Render one image](queries/04_render_one_image.sql) — `FORMAT PNG` |
| 05 | [A contact sheet of 1,024 images](queries/05_contact_sheet.sql) — `FORMAT PNG` |

## Scripts

- `populate/run.sh` — downloads the three files (checked against the MD5s torchvision pins),
  converts each with [`convert.py`](convert.py) and loads all three splits into a staging table,
  which replaces `svhn` only once every split has its exact count. A rerun rebuilds the same table.
- `monitor/run.sh` — total and per-split counts, the per-label counts of the source, labels 0-9,
  every image 3,072 bytes, no blank crops.
