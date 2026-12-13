-- What is here: anime per year and format, and how many of the ten source sites know about them.
--
-- `year` is the year of the season the anime started in, and NULL for 1,557 entries whose
-- sources do not agree on one or have none.
SELECT
    year,
    count() AS anime,
    countIf(type = 'TV') AS tv,
    countIf(type = 'MOVIE') AS movies,
    countIf(type = 'ONA') AS ona,
    countIf(type = 'OVA') AS ova,
    countIf(type = 'SPECIAL') AS specials,
    round(avg(length(sources)), 1) AS avg_sources
FROM anime_offline_database
WHERE year <= toYear(today())
GROUP BY year
ORDER BY year DESC
LIMIT 1000;
