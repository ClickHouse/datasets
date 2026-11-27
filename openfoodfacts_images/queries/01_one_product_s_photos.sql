-- Every photo of one product, without reading a single image.
--
-- The table is sorted by (code, imgid), so this reads a few granules of the small columns. Each
-- row says what the photo is used for (`selected`), who took it, how big it is, and the first
-- words Google Cloud Vision found on it. To look at one, select `thumbnail` with FORMAT RawBLOB
-- and save the output as a .jpg.
SELECT
    imgid,
    uploaded,
    uploader,
    selected,
    width,
    height,
    formatReadableSize(bytes) AS size,
    arraySlice(ocr_labels, 1, 3) AS vision_labels,
    left(replaceAll(ocr_text, '\n', ' '), 80) AS text_on_it
FROM openfoodfacts_images
WHERE code = '3017620422003'
ORDER BY imgid;
