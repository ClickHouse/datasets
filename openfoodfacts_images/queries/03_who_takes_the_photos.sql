-- Who takes the photos, and with what.
--
-- Most images now come from apps built on the Open Food Facts API rather than from its own app:
-- `kiliweb` is Yuka, and the calorie counters behind it upload a photo whenever a user scans a
-- product the database lacks. The size columns are separate from the blobs, so this reads none
-- of the 6.6 TiB of JPEGs.
SELECT
    uploader,
    count() AS images,
    formatReadableSize(sum(bytes)) AS total,
    round(avg(width * height) / 1e6, 2) AS avg_megapixels,
    min(uploaded) AS first_upload,
    max(uploaded) AS last_upload
FROM openfoodfacts_images
WHERE uploaded > 0
GROUP BY uploader
ORDER BY images DESC
LIMIT 1000;
