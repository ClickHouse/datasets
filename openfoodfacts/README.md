# Open Food Facts — every food product in the open database

4,934,907 packaged food products from around the world, each with its barcode, name, brand,
categories, ingredient list, additives, allergens, Nutri-Score, NOVA processing group,
Green-Score and nutrition facts per 100 g. Plus the complete original document for every
product, which carries everything else: the names and ingredient lists in every language, the
parsed ingredient tree with estimated percentages, packaging components, and the photo metadata.

[Open Food Facts](https://world.openfoodfacts.org/) is a non-profit, crowd-sourced database of
food products, started in France in 2012 — "the Wikipedia of food". Volunteers scan a barcode with
the app, photograph the label, and the data is typed in or read off the photos; some of it comes
from bulk imports (the USDA's branded foods database) and from manufacturers through a producer
platform.

## Where it comes from

Open Food Facts publishes a full export every night,
[`openfoodfacts-products.jsonl.gz`](https://static.openfoodfacts.org/data/openfoodfacts-products.jsonl.gz)
— about 14 GB of gzip, one JSON document per product, the same document their product API
returns. We download it, extract the typed columns with one `JSONExtract` per document, keep the
document itself in `doc`, and replace the table.

Of the exports Open Food Facts offers, this is the complete one. The CSV is a flattened,
English-centred subset of about 200 fields; the Parquet on Hugging Face is derived from this file;
the MongoDB dump is the same documents in BSON.

**Only Open Food Facts.** The sister databases — Open Beauty Facts, Open Pet Food Facts and Open
Products Facts — and the Open Prices project are separate databases with their own exports and
are not included. The food export does carry some of their items, though: of the 2026-11-26
rows, 4,897,143 have `product_type = 'food'`, and 25,806 are `beauty`, 9,197 `product`, 2,648
`petfood` and 113 empty — mostly items moved to a sister database whose food copy lingers. Filter
on `product_type = 'food'` when that matters. Product photos are not included either; `doc` has their metadata (ids, sizes,
upload times) and the URLs can be built from it as the
[API documentation](https://openfoodfacts.github.io/openfoodfacts-server/api/) describes.

## Licence

The database is published under the
[Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/), and its
individual contents under the [Database Contents License](https://opendatacommons.org/licenses/dbcl/1-0/).
That allows commercial use, and asks two things of you:

- **attribute**: "Data from Open Food Facts, https://world.openfoodfacts.org, available under the
  ODbL";
- **share alike**: if you publish a database derived from this one, publish it under the ODbL too.

This table is itself such a derived database, which is why it is offered under the same terms.
Contributor user names (`creator`, `last_editor`, the `*_tags` of editors in `doc`) are part of the
public export and are kept.

## Tables

| Table | Rows | Description |
|---|---|---|
| `openfoodfacts_products` | 4,934,907 | one row per product |
| `openfoodfacts_snapshots` | one per load | which nightly export each reload came from |

(As of the 2026-11-26 export; it changes every day.) The products table is 13.7 GiB compressed,
most of it `doc`.

## Two layers: columns and `doc`

The typed columns are the fields people query, named as Open Food Facts names them — so their
[field documentation](https://openfoodfacts.github.io/openfoodfacts-server/api/ref-v2/) applies —
with two exceptions: the `*_t` Unix timestamps are `DateTime` columns without the suffix
(`created_t` is `created`), and `max_imgid` is `images`.

Everything else is in `doc`, the source document as a JSON string. There are thousands of fields
— 2,924 distinct top-level keys in a sample of 20,000 products, most of them per-language
variants like `product_name_de` or `ingredients_text_it`. Reach them with the JSON functions:

```sql
SELECT code, JSONExtractString(doc, 'product_name_fr'), JSONExtractString(doc, 'ingredients_text_fr')
FROM openfoodfacts_products WHERE has(countries_tags, 'en:france') LIMIT 10
```

or cast to the `JSON` type for path access (`doc::JSON`), which is convenient on a few rows and
slow on millions. `doc` is a String rather than a JSON column because a JSON column stores each
path as separate files, and with this many paths a single part had 66,148 files.

## Things to know before you count

- **`id` is the identity, not `code`.** A manufacturer's own copy of a product on the producer
  platform has an `id` of `org-<company>/<barcode>` and the same `code` as the public product, and
  the export includes both. `WHERE id = code` gives the public products only.
- **The export repeats a few products.** The 2026-11-26 file had 46 ids twice: a current
  document and a stale one, usually with an empty `product_type` and an older `last_modified` —
  one of them a product that had since moved to Open Products Facts. The table keeps the one with
  the latest `last_updated` (it is a `ReplacingMergeTree`, compacted to one part before each swap,
  so no `FINAL` is needed).
- **Nutrition is per 100 g (or 100 ml), as the label states it, whichever shape the source used.**
  Open Food Facts moved from a flat `nutriments` object to a new `nutrition` model in 2025-26,
  and most products are now in the new one with the old object empty — a naive read of
  `nutriments` finds nutrition facts for 18% of the database. Here both are normalised to the
  same thing: `fat_100g` … `sodium_100g` and the `nutriments` map (keys without a suffix: `fat`,
  `energy-kcal`, `energy` in kJ, `vitamin-c` in grams). Values Open Food Facts **estimated** from
  the ingredient list are not mixed in; they are in `nutriments_estimated`. `nutrition_per` says
  100g or 100ml, `nutrition_preparation` as sold or prepared. Per-serving figures and the raw
  input sets are in `doc`, under `nutrition.input_sets`. 71% of products have stated nutrition
  facts; the rest have none, only estimates, or (rarely) input sets with no aggregated set, which
  are left NULL here rather than converted.
- **NULL is not zero.** Every nutrient column is NULL when the label does not state it and 0 when
  it says 0. The same goes for `nutriscore_score`, `nova_group`, `environmental_score_score`,
  `ingredients_n`, `additives_n`, `product_quantity` and `serving_quantity`.
- **Use the `_tags` arrays, not the free text.** `categories`, `brands` and `stores` are what
  someone typed; `categories_tags`, `brands_tags` and the rest are normalised taxonomy ids
  (`en:breakfast-cereals`, `en:e330`). `categories_tags` includes every parent, so
  `has(categories_tags, 'en:dairies')` finds yoghurts and cheeses alike.
- **It is crowd-sourced.** Values are sometimes per serving typed into the per-100 g box, or kJ
  where kcal belongs. `data_quality_errors_tags` is Open Food Facts' own verdict — e.g.
  `en:nutrition-value-total-over-105` — and filtering on it, or putting a plausible range on a
  nutrient, is usually wise.
- **The scores are Open Food Facts' computations,** not printed on the pack: Nutri-Score from the
  nutrition facts and category, NOVA from the ingredients, Green-Score (renamed from Eco-Score in
  2025, hence `environmental_score_*`) from the category and packaging. A product with missing
  inputs has `unknown` or NULL.
- **What is in the database is what people scan.** A country's share of ultra-processed products
  here describes the packaged goods its contributors photographed, not its diet.

## How it is kept up to date

The export has no date in its name, so its identity is the ETag of the S3 object behind the URL.
The daily update (09:30 UTC; the export has been landing around 05:40) sends one `HEAD`, compares
the ETag against `openfoodfacts_snapshots`, and stops there if nothing has changed. Otherwise it
downloads, loads a staging table, compacts it to one part — which is where the repeated ids
collapse — refuses to go on if any are left or if there are fewer than 3.5 million products, and
swaps.

**Every load replaces the table.** Open Food Facts publishes daily deltas too, but they carry
changed products, not deleted ones, and products are deleted — duplicates merged, spam removed —
so an appended table would keep products the database no longer has.

A load is a 14 GB download (about eight minutes) and an hour to an hour and a half of parsing,
writing and the final merge, depending on what else the writer is doing.

## Example queries

`queries/` has six: looking up a barcode (and reaching into `doc`), how ultra-processed each
country's shelves are, the most common additives, how the database grew and who added to it, the
sugariest breakfast-cereal brands, and Nutri-Score against vegan status.
