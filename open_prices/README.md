# open_prices — grocery prices read off receipts and shelf tags, by barcode

349,024 prices of products in real shops, each photographed by an Open Food Facts contributor
on a receipt or a price tag, tied to a barcode (or a produce category), a shop on
OpenStreetMap and a date. Mostly France (223 k), then the US, Norway and Germany; 123 countries
in all. The barcodes join straight onto [openfoodfacts](../openfoodfacts/).

- Source: [Open Prices](https://prices.openfoodfacts.org/), exported daily as
  [prices.parquet on Hugging Face](https://huggingface.co/datasets/openfoodfacts/open-prices)
  (also listed on [data.gouv.fr](https://www.data.gouv.fr/datasets/open-prices))
- License: [ODbL](https://opendatacommons.org/licenses/odbl/1.0/) — credit Open Prices and share
  modifications alike. Proof photos are CC BY-SA 4.0 and are not copied here.
- Updates: daily, keyed on the export's SHA-256

## Tables

| Table | Rows | Description |
|---|---|---|
| `open_prices` | 349,024 | one per price, with its proof, its shop and its product |
| `open_prices_snapshots` | one per load | which export each load came from |

## What a row is

`type = 'PRODUCT'` rows carry a `product_code` (barcode) and a price per package;
`type = 'CATEGORY'` rows are loose produce — `en:bananas`, `en:tomatoes` — with `price_per`
saying whether the price is per kilogram, litre or unit. `price` is what was paid, discount
included; `price_without_discount` is set when it was discounted (10% of rows).

```sql
SELECT upper(product_nutriscore_grade) AS nutriscore,
       round(median(toFloat64(price) / product_product_quantity * 1000), 2) AS eur_per_kg
FROM datasets.open_prices
WHERE location_osm_address_country_code = 'FR' AND currency = 'EUR'
  AND product_nutriscore_grade IN ('a', 'b', 'c', 'd', 'e')
  AND product_product_quantity_unit = 'g' AND product_product_quantity >= 50
GROUP BY nutriscore ORDER BY nutriscore
```

| nutriscore | eur_per_kg |
|---|---|
| A | 5.53 |
| B | 8.08 |
| C | 9.00 |
| D | 11.25 |
| E | 13.21 |

In the shops contributors visit, Nutri-Score E groceries cost more than twice as much per
kilogram as grade A. That is mostly about *what* they are (chocolate, cheese, charcuterie against
flour, pulses, vegetables) rather than about healthy food being cheap.

Comparing the same barcodes across French chains puts E.Leclerc and Lidl about 5–9% under the
typical chain and city-centre formats (Franprix, Monop', Carrefour City) 10–20% over
([queries/03](queries/03_cheapest_chain_in_france.sql)).

## Things to know

- **It is crowdsourced, not a sample.** What is priced is what contributors bought or
  photographed, where they live. Counts across countries, shops or months measure participation;
  compare prices on identical barcodes, not averages over whatever was photographed.
- **Proof types differ in kind.** `PRICE_TAG` (266 k) and `RECEIPT` (46 k) are photos;
  `GDPR_REQUEST` (25 k, from 15 proofs) is a contributor's purchase history obtained from a
  retailer and `SHOP_IMPORT` (11 k, from 6 proofs) a shop's own list.
- **9,693 rows have `duplicate_of` set** — marked by moderators as repeats of another price. They
  are kept as the source has them; filter `duplicate_of IS NULL` when counting.
- `owner` is a hash, not a user name. 185 prices have no date.
- `proof_file_path` is relative to `https://prices.openfoodfacts.org/img/`.

## How the load works

The export is one Parquet file overwritten in place. The update reads the SHA-256 Hugging Face
reports for it (`x-linked-etag`), downloads only when it has changed, checks the download hashes
to the same value, and replaces the table through a staging table. Prices are edited and deleted
upstream, so every load is a full replace.
