# Open Food Facts images — every product photo, with its OCR

About ten million photos uploaded to [Open Food Facts](https://world.openfoodfacts.org/):
packaging fronts, ingredient lists, nutrition tables, barcodes, in every language the products
are sold in. Each row is one image, holding three things:

- the original JPEG as the contributor uploaded it;
- Open Food Facts' 400-pixel version of it;
- what Google Cloud Vision read off it: the text in reading order, and the full response
  (words with bounding boxes, logos, labels, safe-search).

It is the companion of [`openfoodfacts`](../openfoodfacts/README.md), and joins to it on the
barcode.

## Where it comes from

Open Food Facts publishes the images in a public S3 bucket,
[`openfoodfacts-images`](https://openfoodfacts-images.s3.eu-west-3.amazonaws.com/README.md)
(AWS eu-west-3), as `data/<barcode split 3/3/3/rest>/<imgid>.jpg`, `<imgid>.400.jpg` and
`<imgid>.json.gz` (the OCR). The bucket also publishes `data/data_keys.gz`, a list of every key.
**The bucket is synchronised once a month**, so the newest few weeks of uploads are not in it
until the next sync.

Measured on the 2026-10-31 index: 30,233,931 keys, which is 10,078,727 images. The originals
average 665 KiB (about 6.4 TiB in all), the 400-pixel versions 23 KiB (220 GiB), and the OCR 12 KiB
gzipped (about 146 KB once unpacked).

## Licence

The photos are under [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/), as
Open Food Facts' [terms of use](https://world.openfoodfacts.org/terms-of-use) state: "Products
images are available under the Creative Commons Attribution ShareAlike licence". That allows
commercial use. Attribute Open Food Facts and its contributors, and share adaptations alike.
The OCR is Open Food Facts' own derived data, published with the images.

## Tables

| Table | Rows | Description |
|---|---|---|
| `openfoodfacts_images` | ~10 M when complete | one row per image |
| `openfoodfacts_images_index` | one per run | which bucket index each run worked from |

## Things to know

- **`code` is the barcode as the bucket spells it**, at least 13 digits, with short codes
  (EAN-8, UPC-E) zero-padded. Join to products on `product_code`, which is the product's own
  `code` (empty if the product has since been deleted).
- **The blobs are the files byte for byte.** Get one out with
  `SELECT image FROM openfoodfacts_images WHERE code = '3017620422003' AND imgid = 1 FORMAT RawBLOB > 1.jpg`.
  `bytes` and `thumbnail_bytes` hold the sizes, so size statistics never read an image.
- **Start with the thumbnail.** It is 30 times smaller than the original and fine for viewing or
  for a vision model; most originals are phone photos of 1–4 megapixels.
- **`selected` is what the photo is for.** `front_fr` is the French front-of-pack image,
  `ingredients_en` the English ingredient list, `nutrition_de` the German nutrition table.
  About half of all images are selected for something; the rest are extra angles and
  duplicates. `has(selected, 'front_en')` finds the canonical English product photo.
- **The metadata comes from the products table**, not the image: `uploader`, `uploaded`,
  `width`, `height`, `selected`. ClickHouse does not decode JPEG.
- **OCR is mostly present** (99.6% on the first unit loaded). `ocr_text` is Vision's
  `fullTextAnnotation.text`. `ocr` is the whole response, for bounding boxes
  (`JSONExtractArrayRaw(ocr, 'responses', 1, 'textAnnotations')`), logos and safe-search.
- **Deleted images can remain.** Open Food Facts removes images (duplicates, people's faces,
  spam), and the loader only appends: removing rows from a table on this storage means
  rewriting its parts. Removal is not implemented yet. An image whose product no longer lists
  it has `uploaded = 0` and an empty `uploader`, which is the best available sign.

## How it is loaded

A unit of work is a range of barcodes: a three-digit prefix, or a run of nine-digit prefixes of
about 20,000 images where three digits would be too many (every short code pads into `000`).
That gives 1,349 units of at most ~22 k images (~15 GB). For each one, the loader asks the table what it already has, downloads
the rest with parallel `curl`, builds the rows in `clickhouse-local` (originals streamed, the
small files joined beside them), and inserts once under a query id derived from what it loads.
The parts are removable by name if the insert fails, and its written row count is checked
against what was staged.

**The table is its own ledger**, so the load can be stopped and restarted at any point. The
daily update sends one `HEAD` for the index and does nothing until the monthly sync changes it,
then loads only the new images. The first full pass is about 6.6 TiB, a day or two of
transfer.
