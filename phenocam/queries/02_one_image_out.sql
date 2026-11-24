-- Pull one image out of the table, byte for byte as the archive served it.
--
--     clickhouse client --database datasets --queries-file 02_one_image_out.sql > harvard.jpg
--
-- The sort key is (site, infrared, local_time, file), so naming the site and a time reads a
-- single granule of the image column - a few megabytes - however large the table is.
SELECT image
FROM phenocam_images
WHERE site = 'harvard' AND NOT infrared
  AND local_time >= '2021-10-15 12:00:00'
ORDER BY local_time
LIMIT 1
FORMAT RawBLOB;
