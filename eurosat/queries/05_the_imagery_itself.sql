-- The raw bytes, for when you do want to open one.
--
--     SELECT image FROM datasets.eurosat WHERE id = 'forest-1'
--     INTO OUTFILE 'forest-1.tif' FORMAT RawBLOB
--
-- Every image is a cloud-optimized GeoTIFF; 'II' at the front is little-endian TIFF, which is
-- what every one of these is. The size barely varies because every patch is the same shape -
-- 64 x 64 x 13 bands of uint16 - so a patch far from the mean is one worth looking at.
SELECT id,
       label,
       length(image) AS bytes,
       substring(image, 1, 2) AS byte_order,
       crs,
       round(lat, 3) AS lat,
       round(lon, 3) AS lon
FROM eurosat
ORDER BY abs(length(image) - (SELECT avg(length(image)) FROM eurosat)) DESC
LIMIT 15;
