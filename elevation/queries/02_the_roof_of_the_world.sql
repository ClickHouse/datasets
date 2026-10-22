-- The highest ground in every country-sized box, without reading a single height array.
--
-- `max_m` is precomputed per square and there are minmax indexes on it, so "where is the land
-- above 8,000 m" touches almost none of the table. The answer is the Himalaya and the Karakoram,
-- and nowhere else on Earth.
SELECT
    round(lat) AS lat,
    round(lon) AS lon,
    max(max_m) AS highest_m,
    count() AS squares
FROM elevation_tiles
WHERE max_m > 8000
GROUP BY lat, lon
ORDER BY highest_m DESC
LIMIT 20;
