-- A third of the directory is postcodes that no longer exist, and they are here on purpose:
-- a 1998 house sale happened at a 1998 postcode.
--
-- How many were retired each year, and how long they lasted.
SELECT toYear(terminated) AS retired,
       count() AS postcodes,
       round(avg(dateDiff('year', introduced, terminated)), 1) AS avg_lifetime_years
FROM uk_postcodes
WHERE terminated IS NOT NULL AND introduced > toDate('1970-01-01')
GROUP BY retired
ORDER BY retired DESC
FORMAT Chart
SETTINGS chart_type = 'line', chart_y = 'postcodes';
