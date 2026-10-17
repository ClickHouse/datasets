-- What America does for a living, and how that changed over twenty years. One row per NAICS
-- sector per year, from the workplace file.
--
-- The twenty CNS columns are a partition of C000, so this sums each one separately rather than
-- adding them together - see lodes_wac.sql.
SELECT year,
       round(sum(C000) / 1e6, 2) AS total_jobs_m,
       round(sum(CNS05) / 1e6, 2) AS manufacturing_m,
       round(sum(CNS07) / 1e6, 2) AS retail_m,
       round(sum(CNS16) / 1e6, 2) AS health_care_m,
       round(sum(CNS12) / 1e6, 2) AS professional_m,
       round(sum(CNS18) / 1e6, 2) AS food_service_m
FROM lodes_wac
GROUP BY year
ORDER BY year;
