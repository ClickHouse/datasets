-- Every photo uploaded to Open Food Facts: one row per image, with the original JPEG as sent by the
-- contributor, Open Food Facts' 400-pixel version of it, and the text Google Cloud Vision read off
-- it. About ten million images of some four million products - packaging fronts, ingredient
-- lists, nutrition tables, barcodes, receipts - from the public `openfoodfacts-images` bucket.
--
-- `image` and `thumbnail` are the JPEG files byte for byte (CODEC(NONE): they are compressed
-- already). Read them with `FORMAT RawBLOB`, or put the thumbnail in a browser through a data URL.
-- Most queries never need to touch them: `bytes`, `width`, `height` and the OCR are separate
-- columns, and a column store reads only what is asked for.
--
-- `code` is the barcode as the bucket spells it: always at least 13 digits, with shorter codes
-- (EAN-8, UPC-E) zero-padded, because the bucket's directory layout is built that way. Join to
-- openfoodfacts_products on `product_code`, which is the product's own `code` as found at load
-- time, or empty when the product is no longer in the database.
--
-- The metadata columns - uploader, uploaded, width, height, selected - come from the product's
-- `images` object in openfoodfacts_products, not from the image: ClickHouse does not decode JPEG.
-- They are 0 / empty for an image the product no longer lists (deleted images can stay in the
-- bucket) or whose product is gone. `selected` is how Open Food Facts uses the photo: 'front_fr'
-- means it is the French front-of-pack image, 'ingredients_en', 'nutrition_de', 'packaging_it'.
--
-- The OCR is the full Google Cloud Vision response (`ocr`), and two things lifted out of it:
-- `ocr_text`, the text in reading order, and `ocr_labels`, Vision's guesses at what the photo
-- shows ('Food', 'Ingredient', 'Packaging and labeling', ...). Images uploaded before Open Food
-- Facts started running OCR, or that it never processed, have none.
--
-- The bucket is synchronised with Open Food Facts once a month, so the newest few weeks of uploads
-- are missing until the next sync. License: the photos are CC BY-SA 3.0, as Open Food Facts
-- publishes them.
ATTACH TABLE datasets.openfoodfacts_images UUID 'bada264f-517d-5fa4-982a-6347234144d3'
(
    code String COMMENT 'Barcode as in the bucket path: 13 digits or more, short codes zero-padded',
    imgid UInt32 COMMENT 'The image''s number within the product, in upload order from 1',
    product_code String COMMENT 'The matching openfoodfacts_products.code; empty if the product is gone',
    uploader LowCardinality(String) COMMENT 'Contributor or app that uploaded it (kiliweb is Yuka)',
    uploaded DateTime COMMENT '1970-01-01 if the product no longer lists the image',
    width UInt16 COMMENT 'Pixels of the original, from the product record; 0 if unknown',
    height UInt16,
    selected Array(LowCardinality(String)) COMMENT 'The roles Open Food Facts uses it for: front_fr, ingredients_en, nutrition_de, packaging_it, ...',
    bytes UInt32 COMMENT 'Length of image, so that size queries need not read the JPEGs',
    image String CODEC(NONE) COMMENT 'The original JPEG as uploaded; empty if the bucket has only the derivatives',
    thumbnail_bytes UInt32,
    thumbnail String CODEC(NONE) COMMENT 'Open Food Facts'' 400-pixel JPEG of the same image',
    ocr_created DateTime COMMENT 'When the OCR ran; 1970-01-01 if there is none',
    ocr_text String CODEC(ZSTD(3)) COMMENT 'Google Cloud Vision fullTextAnnotation.text',
    ocr_labels Array(LowCardinality(String)) COMMENT 'Vision labelAnnotations, most confident first',
    ocr String CODEC(ZSTD(3)) COMMENT 'The whole Vision response as JSON: words, bounding boxes, logos, safe search'
)
ENGINE = MergeTree
ORDER BY (code, imgid)
-- The same two size settings as phenocam_images: units arrive as inserts of a few gigabytes, and
-- left alone ClickHouse would merge them to 150 GB, rewriting several terabytes through object
-- storage more than once. Twenty gibibytes is a part big enough to read well.
SETTINGS disk = 'datasets',
         max_bytes_to_merge_at_max_space_in_pool = 21474836480,
         parts_to_delay_insert = 8000, parts_to_throw_insert = 12000, refresh_parts_interval = 3600;
