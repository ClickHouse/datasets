-- Full-text search over what is printed on ten million packages.
--
-- `ocr_text` is the text Google Cloud Vision read off each photo, so this finds products by
-- what their label says rather than by what someone typed into the database - here, packaging
-- that prints a "palm oil free" claim. Swap in any phrase; the search is a scan of one
-- compressed text column and never touches the images.
SELECT
    code,
    imgid,
    selected,
    left(replaceAll(ocr_text, '\n', ' '), 120) AS text_on_it
FROM openfoodfacts_images
WHERE ocr_text ILIKE '%palm oil free%'
LIMIT 1000;
