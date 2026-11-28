-- Pull one photo out of the table as a JPEG file.
--
--     clickhouse client --database datasets --queries-file 04_one_photo_out.sql > nutella.jpg
--
-- `selected` says which photo Open Food Facts shows as the French front of the jar. The sort key
-- is (code, imgid), so the query reads one granule of the thumbnail column - about a hundred
-- kilobytes of the 6.6 TiB. Select `image` instead of `thumbnail` for the original upload at
-- full resolution.
SELECT thumbnail
FROM openfoodfacts_images
WHERE code = '3017620422003' AND has(selected, 'front_fr')
LIMIT 1
FORMAT RawBLOB;
