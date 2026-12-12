-- How the medium changed: the share of each year's anime carrying a few tags, from 1990.
--
-- Tags are the union of what the source sites assign, lower-cased.
SELECT
    year,
    count() AS anime,
    round(countIf(has(tags, 'isekai')) / count(), 3) AS isekai,
    round(countIf(has(tags, 'idol')) / count(), 3) AS idol,
    round(countIf(has(tags, 'mecha')) / count(), 3) AS mecha,
    round(countIf(has(tags, 'school')) / count(), 3) AS school,
    round(countIf(has(tags, 'full cgi')) / count(), 3) AS full_cgi
FROM anime_offline_database
WHERE year BETWEEN 1990 AND toYear(today()) - 1
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'isekai, idol, mecha, school, full_cgi';
