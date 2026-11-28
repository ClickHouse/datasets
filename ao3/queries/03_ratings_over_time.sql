-- How the mix of ratings changed: the share of each year's works under each of AO3's five ratings.
--
-- The ratings are tags 9 to 13. All but 209 works carry exactly one: 158 have none and 51 have two.
SELECT
    toYear(creation_date) AS year,
    count() AS works,
    round(countIf(has(tags, 10)) / count(), 3) AS general,
    round(countIf(has(tags, 11)) / count(), 3) AS teen,
    round(countIf(has(tags, 12)) / count(), 3) AS mature,
    round(countIf(has(tags, 13)) / count(), 3) AS explicit,
    round(countIf(has(tags, 9)) / count(), 3) AS not_rated
FROM ao3_works
WHERE year >= 2009
GROUP BY year
ORDER BY year;
