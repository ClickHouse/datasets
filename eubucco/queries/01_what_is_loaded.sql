-- The coverage, country by country - and how much each cadastre actually records.
--
-- This is the first query to run and the one that governs every other. A country with 0% age
-- is not a country where buildings have no age; it is a country whose cadastre does not
-- publish one. Averaging a column across the whole table silently averages across whichever
-- countries happen to record it.
SELECT country,
       count() AS buildings,
       round(100.0 * countIf(height IS NOT NULL) / count(), 1) AS pct_height,
       round(100.0 * countIf(construction_year IS NOT NULL) / count(), 1) AS pct_age,
       round(100.0 * countIf(type NOT IN ('', 'unknown')) / count(), 1) AS pct_type,
       round(median(area_m2)) AS median_m2,
       round(avg(height), 1) AS mean_height_m
FROM eubucco
GROUP BY country
ORDER BY buildings DESC;
