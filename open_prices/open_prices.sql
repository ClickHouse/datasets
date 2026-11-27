-- Prices of groceries and other products, read off receipts and shelf tags by Open Food Facts
-- contributors, in 120-odd countries since 2023.
--
-- Open Prices is Open Food Facts' crowdsourced price database: a contributor photographs a
-- receipt or a price tag, and each price on it becomes a row tied to a barcode (or, for loose
-- fruit and vegetables, a category), a shop on OpenStreetMap and a date. The photo is the proof
-- and every price keeps a link to it. Most rows are from France; the US, Norway and Germany
-- follow.
--
--     SELECT date, price, currency, location_osm_name FROM datasets.open_prices
--     WHERE product_code = '3017620422003' ORDER BY date
--
-- A barcode joins to datasets.openfoodfacts_products on `code`. `price` is what was paid,
-- discount included; `price_per` is set only for category items (per kilogram, litre or unit) -
-- a barcoded product's price is per package. `owner` is a hash, not a user name. Rows with
-- `duplicate_of` set were marked by moderators as repeats of another price and are kept as the
-- source has them.
--
-- Open Food Facts / Open Prices, ODbL. Proof images are CC BY-SA 4.0 and are not copied here;
-- `proof_file_path` is relative to https://prices.openfoodfacts.org/img/.
ATTACH TABLE datasets.open_prices UUID 'be8864b6-91de-5cf1-b4c0-fa60bb178906'
(
    product_code String COMMENT 'Barcode; empty for a category item',
    date Nullable(Date) COMMENT 'When the price was seen',
    id UInt64 COMMENT 'Price id in the Open Prices database',
    type LowCardinality(String) COMMENT 'PRODUCT (a barcode) or CATEGORY (loose produce)',
    product_name String COMMENT 'As entered with the price, mostly empty; see product_product_name',
    category_tag LowCardinality(String) COMMENT 'Open Food Facts category, for category items',
    labels_tags Array(LowCardinality(String)),
    origins_tags Array(LowCardinality(String)),
    price Decimal(10, 3) COMMENT 'What was paid, discount included, in `currency`',
    price_is_discounted Bool,
    price_without_discount Nullable(Decimal(10, 3)),
    discount_type LowCardinality(String),
    price_per LowCardinality(String) COMMENT 'KILOGRAM, LITER or UNIT for category items; empty means per package',
    currency LowCardinality(String),
    receipt_quantity Nullable(Float32) COMMENT 'How many were bought, when read off a receipt',
    owner String COMMENT 'A hash of the contributor',
    source LowCardinality(String) COMMENT 'The app or tool the price was entered with',
    tags Array(LowCardinality(String)),
    duplicate_of Nullable(UInt64) COMMENT 'Set when moderators marked this a repeat of another price',
    created DateTime64(3, 'UTC'),
    updated DateTime64(3, 'UTC'),

    proof_id Nullable(UInt32),
    proof_type LowCardinality(String) COMMENT 'RECEIPT, PRICE_TAG, GDPR_REQUEST or SHOP_IMPORT',
    proof_file_path String COMMENT 'Relative to https://prices.openfoodfacts.org/img/',
    proof_date Nullable(Date),
    proof_currency LowCardinality(String),
    proof_receipt_price_count Nullable(UInt32),
    proof_receipt_price_total Nullable(Decimal(10, 3)),
    proof_receipt_online_delivery_costs Nullable(Decimal(10, 3)),

    location_id Nullable(UInt32),
    location_type LowCardinality(String) COMMENT 'OSM (a shop on OpenStreetMap) or ONLINE',
    location_osm_type LowCardinality(String),
    location_osm_id Nullable(UInt64),
    location_osm_name String,
    location_osm_display_name String,
    location_osm_tag_key LowCardinality(String),
    location_osm_tag_value LowCardinality(String),
    location_osm_brand LowCardinality(String),
    location_osm_address_postcode String,
    location_osm_address_city String,
    location_osm_address_country LowCardinality(String),
    location_osm_address_country_code LowCardinality(String) COMMENT 'ISO 3166-1 alpha-2',
    location_osm_lat Nullable(Float64),
    location_osm_lon Nullable(Float64),
    location_website_url String COMMENT 'For an ONLINE location',

    product_id Nullable(UInt64),
    product_product_name String COMMENT 'The product''s name in Open Food Facts',
    product_brands String,
    product_quantity String COMMENT 'Package size as written, e.g. 400 g',
    product_product_quantity Nullable(Int64) COMMENT 'Package size as a number, in product_product_quantity_unit',
    product_product_quantity_unit LowCardinality(String),
    product_categories_tags Array(LowCardinality(String)),
    product_brands_tags Array(LowCardinality(String)),
    product_labels_tags Array(LowCardinality(String)),
    product_nutriscore_grade LowCardinality(String),
    product_ecoscore_grade LowCardinality(String),
    product_nova_group Nullable(UInt8),
    product_image_url String,
    product_source LowCardinality(String) COMMENT 'Which Open Food Facts database the product is in'
)
ENGINE = MergeTree
ORDER BY (product_code, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
