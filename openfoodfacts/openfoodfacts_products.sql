-- Every product in Open Food Facts: one row per barcode, with its name, brand, categories,
-- ingredients, additives, allergens, Nutri-Score, NOVA group, Green-Score, the per-100 g
-- nutrition facts and the complete original document.
--
-- Two layers. The typed columns are the fields people query - lifted out of the source document,
-- renamed only where a name had to be (`created_t` is `created`, a DateTime) and otherwise named
-- as Open Food Facts names them, so their documentation applies. `doc` is the whole document
-- exactly as the export has it, for the thousands of fields that are not columns here: names and
-- ingredient lists in every language (`product_name_fr`, `ingredients_text_de`), the parsed
-- ingredient tree, the packaging components, the image metadata, the Nutri-Score and Green-Score
-- computations. Query it with JSONExtract*, or cast it: `doc::JSON`.
--
-- `doc` is a String and not a JSON column on purpose. The documents have thousands of distinct
-- paths - 2,924 top-level keys in a 20,000-product sample, before nesting - and a JSON column
-- stores each path as its own files: a merged part of that sample had 66,148 of them, on a disk
-- that pays a request per file. Capping the dynamic paths made it larger than plain ZSTD text.
--
-- Nutrition is normalised across the two shapes the source uses - the older flat `nutriments`
-- object and the 2025-26 `nutrition` model, whose aggregated set is what these columns come
-- from - so every value is per 100 g (or 100 ml for drinks) as stated on the label. Values Open
-- Food Facts estimated from the ingredient list are kept apart, in nutriments_estimated. The
-- per-serving figures and the input sets as entered are in doc.
--
-- Nullability is meaningful. A nutrient column is NULL when the product does not state it and 0
-- when it states zero; nutriscore_score, nova_group, environmental_score_score, ingredients_n,
-- additives_n, product_quantity and serving_quantity are NULL when absent or not a number. The
-- *_tags arrays are Open Food Facts' normalised, language-prefixed taxonomy ids ('en:milk',
-- 'fr:...' for an entry not in the taxonomy yet) - use them rather than the free-text fields
-- beside them. Timestamps of 1970-01-01 mean "never": last_image for a product with no photo.
--
-- This is crowd-sourced data and reads like it: barcodes with a leading zero and without one can
-- be the same product, nutrient values are sometimes per serving entered as per 100 g, and
-- data_quality_errors_tags is Open Food Facts' own list of what its checks found wrong.
--
-- The identity is `id`, not `code`. Open Food Facts' producer platform keeps a company's own copy
-- of a product under `org-<company>/<barcode>`, and the export includes those beside the public
-- product, so a barcode can appear more than once (16 did on 2026-11-26). Filter on
-- `id = code` for the public products only.
--
-- One row per id, which the export itself does not quite manage: the 2026-11-26 file carried
-- 46 products twice under the same `_id` - a current document and a stale one, typically
-- with an empty product_type and an older last_modified, including one product that had since
-- moved to Open Products Facts. The database behind it has one document per `_id`, so this table
-- does too: a ReplacingMergeTree keeps the copy with the latest last_updated, and every load is
-- merged to a single part with OPTIMIZE FINAL before it is swapped in, so the collapse has already
-- happened when readers see it.
--
-- Sorted by barcode, which is how products are looked up.
ATTACH TABLE datasets.openfoodfacts_products UUID '996b209e-d3f4-5449-855b-19eb46f50fff'
(
    code String COMMENT 'The barcode (EAN-13, UPC-A, EAN-8, ...) as entered',
    id String COMMENT 'The source _id: the barcode, or org-<company>/<barcode> for a producer-platform copy. Unique',
    product_type LowCardinality(String) COMMENT 'food, or beauty / petfood / product for items that belong to a sister database',
    created DateTime COMMENT 'created_t: when the product was added',
    last_modified DateTime COMMENT 'last_modified_t: the last edit by a contributor',
    last_updated DateTime COMMENT 'last_updated_t: the last change of any kind, including automatic recomputation',
    last_image DateTime COMMENT 'last_image_t: the last photo upload; 1970-01-01 if none',
    creator LowCardinality(String) COMMENT 'The contributor or import (e.g. usda-ndb-import) that created it',
    last_editor LowCardinality(String),
    rev UInt32 COMMENT 'Revision number: how many times it has been saved',
    lang LowCardinality(String) COMMENT 'Main language of the product',
    obsolete Bool COMMENT 'Withdrawn from sale',
    product_name String COMMENT 'In the main language; other languages are product_name_<lc> in doc',
    generic_name String,
    quantity String COMMENT 'As printed: ''500 g'', ''6 x 33 cl''',
    product_quantity Nullable(Float64) COMMENT 'quantity parsed, in product_quantity_unit',
    product_quantity_unit LowCardinality(String),
    serving_size String,
    serving_quantity Nullable(Float64),
    brands String COMMENT 'Free text, comma separated',
    brands_tags Array(LowCardinality(String)),
    brand_owner String COMMENT 'The owning company, mostly from US/USDA imports',
    categories String COMMENT 'Free text, comma separated',
    categories_tags Array(LowCardinality(String)) COMMENT 'Category taxonomy ids, including every parent category',
    labels_tags Array(LowCardinality(String)) COMMENT 'Organic, fair trade, gluten-free, ...',
    origins_tags Array(LowCardinality(String)) COMMENT 'Origin of the ingredients',
    manufacturing_places String,
    emb_codes_tags Array(LowCardinality(String)) COMMENT 'Packager codes (EU health marks such as fr-29-232-001-ce)',
    stores String,
    countries_tags Array(LowCardinality(String)) COMMENT 'Countries where it is sold',
    packaging_tags Array(LowCardinality(String)),
    packaging_materials_tags Array(LowCardinality(String)),
    ingredients_text String CODEC(ZSTD(3)) COMMENT 'In ingredients_lc; other languages are ingredients_text_<lc> in doc',
    ingredients_lc LowCardinality(String),
    ingredients_n Nullable(UInt16),
    ingredients_tags Array(LowCardinality(String)) COMMENT 'Recognised ingredients, including their parents (en:chicken, en:poultry)',
    ingredients_analysis_tags Array(LowCardinality(String)) COMMENT 'Palm oil, vegan and vegetarian status, each possibly ''maybe'' or ''unknown''',
    additives_n Nullable(UInt16),
    additives_tags Array(LowCardinality(String)) COMMENT 'E-numbers: en:e330',
    allergens_tags Array(LowCardinality(String)),
    traces_tags Array(LowCardinality(String)) COMMENT '''May contain'' allergens',
    nutriscore_grade LowCardinality(String) COMMENT 'a-e, or unknown / not-applicable',
    nutriscore_score Nullable(Int16) COMMENT 'The points behind the grade; lower is better',
    nova_group Nullable(UInt8) COMMENT 'NOVA processing class 1-4; 4 is ultra-processed',
    environmental_score_grade LowCardinality(String) COMMENT 'Green-Score (formerly Eco-Score): a-plus, a-f, unknown, not-applicable',
    environmental_score_score Nullable(Int16),
    pnns_groups_1 LowCardinality(String) COMMENT 'French PNNS food group, coarse',
    pnns_groups_2 LowCardinality(String) COMMENT 'French PNNS food group, fine',
    food_groups_tags Array(LowCardinality(String)),
    nutrient_levels Map(LowCardinality(String), LowCardinality(String)) COMMENT 'fat, saturated-fat, sugars, salt -> low / moderate / high',
    energy_kcal_100g Nullable(Float64),
    energy_100g Nullable(Float64) COMMENT 'Energy in kJ per 100 g (Open Food Facts'' energy is always kJ)',
    fat_100g Nullable(Float64) COMMENT 'Grams per 100 g, as are the nutrient columns that follow',
    saturated_fat_100g Nullable(Float64),
    carbohydrates_100g Nullable(Float64),
    sugars_100g Nullable(Float64),
    fiber_100g Nullable(Float64),
    proteins_100g Nullable(Float64),
    salt_100g Nullable(Float64),
    sodium_100g Nullable(Float64),
    nutriments Map(LowCardinality(String), Float64) COMMENT 'Every nutrient the label states, per 100 g or 100 ml, in grams (energy in kJ, energy-kcal in kcal, a few in %): fat, sugars, vitamin-c, ...',
    nutriments_estimated Map(LowCardinality(String), Float64) COMMENT 'Nutrients Open Food Facts estimated from the ingredients, same units; not on the label',
    nutrition_per LowCardinality(String) COMMENT '100g or 100ml; empty for products still in the older nutriments shape, whose values are per 100 g or 100 ml all the same',
    nutrition_preparation LowCardinality(String) COMMENT 'as_sold or prepared (e.g. made up with milk)',
    no_nutrition_data Bool COMMENT 'The package has no nutrition facts',
    completeness Float32 COMMENT '0-1, Open Food Facts'' own measure of how complete the entry is',
    popularity_key Int64,
    unique_scans_n UInt32 COMMENT 'Distinct scans in the apps over the last year counted',
    images UInt32 COMMENT 'max_imgid: how many photos have been uploaded',
    states_tags Array(LowCardinality(String)) COMMENT 'Which parts of the entry are completed or to be completed',
    data_quality_errors_tags Array(LowCardinality(String)),
    doc String CODEC(ZSTD(3)) COMMENT 'The whole product document from the export, as JSON'
)
ENGINE = ReplacingMergeTree(last_updated)
ORDER BY (code, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
