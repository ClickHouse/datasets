# mnist — MNIST and its family, 3.4 million images as raw pixels

MNIST, the dataset nearly every machine learning course starts with, and the datasets made in
its image: the full NIST collection it was cut from, its reconstruction with the 50,000 test
digits it lost, Fashion-MNIST, three sets of cursive Japanese, and EMNIST's letters. Every image
is in the table as its raw bytes, so SQL can measure, compare, classify and draw them without a
decoder.

![One row from each table: MNIST, Fashion-MNIST, Kuzushiji-MNIST, Kuzushiji-49, EMNIST letters, EMNIST byclass, NIST SD19 and Kuzushiji-Kanji](images/family.png)

*One row from each table, drawn by `queries/08` from the stored pixels: MNIST, Fashion-MNIST,
Kuzushiji-MNIST, Kuzushiji-49, EMNIST letters, EMNIST byclass, NIST SD19 in form order, and
Kuzushiji-Kanji.*

## Tables

| Table | Images | Classes | Source | Licence |
|---|---|---|---|---|
| `mnist` | 70,000 | 10 | [MNIST](https://yann.lecun.com/exdb/mnist/) (LeCun, Cortes, Burges, 1998), PyTorch's mirror; writers from QMNIST | CC BY-SA 3.0 (see below) |
| `qmnist` | 120,000 | 10 | [QMNIST](https://github.com/facebookresearch/qmnist) (Yadav and Bottou, 2019) | BSD |
| `xnist` | 402,953 | 10 | QMNIST's preprocessing of every digit in NIST Special Database 19 | BSD |
| `fashion_mnist` | 70,000 | 10 | [Fashion-MNIST](https://github.com/zalandoresearch/fashion-mnist) (Xiao, Rasul, Vollgraf, 2017) | MIT |
| `kmnist` | 70,000 | 10 | [Kuzushiji-MNIST](https://github.com/rois-codh/kmnist) (Clanuwat et al., 2018), ROIS-DS CODH | CC BY-SA 4.0 |
| `kuzushiji49` | 270,912 | 49 | Kuzushiji-49, same source | CC BY-SA 4.0 |
| `kuzushiji_kanji` | 140,424 | 3,832 | Kuzushiji-Kanji, same source, 64 x 64 | CC BY-SA 4.0 |
| `emnist` | 2,255,710 | 62 / 47 / 26 / 10 | [EMNIST](https://www.nist.gov/itl/products-and-services/emnist-dataset) (Cohen et al., 2017), all six splits | none stated; NIST SD19 |

Every image but the Kanji is 28 x 28 greyscale.

**Licences.** MNIST's own page, now offline, said that Yann LeCun and Corinna Cortes hold the
copyright of MNIST, a derivative of the NIST datasets, and make it available under CC BY-SA 3.0;
Hugging Face's card says MIT, without a source, and the original statement is the one followed
here. EMNIST states no licence of its own: it is derived from NIST Special Database 19, which NIST
distributes as a free Standard Reference Data download. The Kuzushiji sets are CC BY-SA 4.0,
QMNIST BSD and Fashion-MNIST MIT, as their repositories state. Share-alike terms carry over to
anything derived from these tables.

## The pixels are in the row

`pixels` is the image: one byte per pixel, row-major, 0 for the background and 255 for full ink.
Pixel (x, y) of a 28 x 28 image is byte `y * 28 + x`, and one `reinterpret` turns the whole image
into an array:

```sql
-- How much ink each digit takes. A 1 lights 86 pixels; a 0, 192.
SELECT label, round(avg(arrayCount(p -> p > 0, reinterpret(pixels, 'Array(UInt8)')))) AS lit
FROM datasets.mnist GROUP BY label ORDER BY label
```

The layout is the same in all eight tables; only `kuzushiji_kanji` is a different size, 64 x 64.
That took one repair: EMNIST ships every image transposed, which is why every EMNIST tutorial has
a line that flips it back, and the loader turns them upright instead. `pixels` is a String
rather than `FixedString(784)` because ClickHouse refuses a FixedString longer than 256 bytes
unless `allow_suspicious_fixed_string_types` is set, on the reader's side as well; the monitor
checks every length.

## Drawing them with `FORMAT PNG`

```bash
clickhouse client --database datasets --queries-file mnist/queries/05_contact_sheet.sql > sheet.png
```

`FORMAT PNG` takes columns `x`, `y` and `v` (greyscale) and paints them, and
`output_format_image_width` / `_height` size the canvas to fit. Every image on this page is the
output of a query in `queries/`, run as it stands.

| The first sixteen training images of each class (`05`) |
|---|
| ![MNIST contact sheet](images/contact-sheet.png) |

| The mean image of each class, all 70,000 (`06`) |
|---|
| ![The ten mean digits](images/average-images.png) |

The averages are one `GROUP BY` with `sumForEach` over the pixel arrays. They are a classifier
too: give each test image the label of the nearest mean and MNIST comes out 82.0% right.

## A classifier in one query

`queries/07` is nearest-neighbour classification - LeCun's baseline - as a single `CROSS JOIN`:
each test image takes the label of the closest of the 60,000 training images by Euclidean
distance over the raw pixels, `argMin(train.label, L2SquaredDistance(test.v, train.v))`. 200
test images take ten seconds and get 4.5% wrong; all 10,000 take seven minutes on 16 threads and
get **3.09%** wrong, which is exactly the figure LeCun's table gives for k-NN with Euclidean
distance.

MNIST's test set is not shuffled, and that matters for any sample of it. Its two halves come from
different writers, and the writer columns say which: ids 0 to 4,999 are all high-school students,
ids 5,000 to 9,999 are Census Bureau staff but for one image. The same classifier gets 4.42% of
the first half wrong and 1.76% of the second. LeCun's MNIST page described this the other way
round - the first 5,000 from NIST's training set and "cleaner and easier" - and the provenance and
the error rates both disagree with it. `07` samples every fiftieth image so as to straddle both.

## Who wrote MNIST

MNIST never said who wrote its digits; QMNIST found out. Yadav and Bottou rebuilt MNIST's
preprocessing from NIST Special Database 19 until it matched MNIST's training set one image for
one, which traced each image to its NIST form - and since QMNIST keeps MNIST's order, those
writer columns are joined into `mnist` here. The loader checks the alignment rather than
trusting it: both sources give the same label for all 70,000.

| | Images | Staff | Students | Writers |
|---|---|---|---|---|
| train | 60,000 | 30,950 | 29,050 | 539 (289 staff, 250 students) |
| test | 10,000 | 4,999 | 5,001 | 297 (48 staff, 249 students) |

NIST's digits came from Census Bureau employees and from high-school students, whose writing is
harder to read. MNIST mixed the two half and half into both sets but never let a writer appear
on both sides: it cut them by writer number (training has staff 0-288 and students 2100-2349,
test has staff 326-373 and students 2351-2599). Every test image is by a stranger to the
training set. `queries/03` shows the split.

`qmnist` adds the 50,000 test digits MNIST dropped - its test set is MNIST's 10,000 followed by
those - and `xnist` holds all 402,953 digits of NIST SD19, which both are drawn from:
`nist_index` in the first two is `id` in the third. QMNIST's README reports a LeNet-5 at 0.82%
error on MNIST's test set and 1.08% on the lost 50,000, and the writers do not explain the
difference: students wrote 50.0% of the one and 49.2% of the other.

## Things in the sources worth knowing

- **NIST's class code is not ASCII.** `nist_class` is 30 to 39: the hex code 0x30 of '0',
  written out as the decimal number 30. It is always `30 + label`.
- **Three NIST digits appear twice.** `xnist.duplicate_of` points at the earlier copy and is NULL
  otherwise; the source writes 0 for "none", which is also a valid id.
- **Blank images.** Kuzushiji-49's test image 14953 (a こ) and 28 Kuzushiji-Kanji images are
  all zeros in the source. The monitor counts them exactly.
- **Kuzushiji-49 is capped, not balanced.** 31 of the 49 classes have exactly 7,000 images, 6,000
  train and 1,000 test; the rest keep the proportions of the books, down to 456 of ゑ.
- **Kuzushiji-Kanji has a long tail**: 13 classes have more than a thousand images and 1,866 of
  the 3,832 have five or fewer.
- **EMNIST's splits overlap.** `byclass` and `bymerge` are the same 814,255 images labelled two
  ways and the others are drawn from them, so pick one with `split_name`. Each has its own label
  numbering; `chars` says what a label means in its split, e.g. `'Cc'` for a merged class.

## Loading

`populate` downloads 26 files (about 1.2 GB), checks each against a pinned MD5 - these datasets do
not change, so a different sum means a corrupt download or a mirror serving something else, and
the load stops - and converts them with `convert.py`, which writes `RowBinaryWithNamesAndTypes` so
the server checks every column's name and type. Each table goes through a staging table and is
swapped in whole, after the converter's row count and the server's agree. The whole family loads
in about five minutes, most of it the downloads. The original yann.lecun.com/exdb/mnist answers
404; MNIST comes from PyTorch's mirror, and its four files match the sums torchvision pins.

## Citations

- Y. LeCun, L. Bottou, Y. Bengio, P. Haffner. Gradient-based learning applied to document
  recognition. Proc. IEEE, 1998.
- C. Yadav, L. Bottou. Cold Case: The Lost MNIST Digits. NeurIPS 2019. arXiv:1905.10498.
- H. Xiao, K. Rasul, R. Vollgraf. Fashion-MNIST: a Novel Image Dataset for Benchmarking Machine
  Learning Algorithms. arXiv:1708.07747, 2017.
- T. Clanuwat, M. Bober-Irizar, A. Kitamoto, A. Lamb, K. Yamamoto, D. Ha. Deep Learning for
  Classical Japanese Literature. arXiv:1812.01718, 2018. The Kuzushiji datasets are by the
  ROIS-DS Center for Open Data in the Humanities, created by the National Institute of Japanese
  Literature, and distributed under CC BY-SA 4.0.
- G. Cohen, S. Afshar, J. Tapson, A. van Schaik. EMNIST: an extension of MNIST to handwritten
  letters. arXiv:1702.05373, 2017.
