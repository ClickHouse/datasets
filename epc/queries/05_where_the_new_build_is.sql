-- Where the A and B certificates cluster, to the nearest kilometre.
--
-- An A or B rating in England and Wales almost always means new build - the existing stock
-- very rarely gets there, whatever the retrofit does - so this is effectively a map of where
-- building has happened. Rounding the coordinates to three decimals is about 100 m, so the
-- grouping below is a city block.
SELECT round(lat, 2) AS lat,
       round(lon, 2) AS lon,
       any(local_authority_name) AS authority,
       count() AS certificates,
       countIf(current_rating IN ('A','B')) AS a_or_b,
       round(100.0 * countIf(current_rating IN ('A','B')) / count(), 1) AS pct_a_or_b
FROM epc
WHERE current_rating IN ('A','B','C','D','E','F','G')
GROUP BY lat, lon
HAVING certificates > 300
ORDER BY pct_a_or_b DESC, certificates DESC
LIMIT 1000;
