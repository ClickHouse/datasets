-- The age of the building stock, by decade, for the countries that record it.
--
-- The post-war reconstruction and the 1960s-70s housing booms are the two peaks you should
-- expect to see. Years before 1800 are a long thin tail of genuinely old buildings mixed with
-- placeholder values the cadastres use - the Dutch register offers buildings built in year 5 -
-- which is why this filters rather than trusting the column.
SELECT intDiv(construction_year, 10) * 10 AS decade,
       count() AS buildings,
       uniqExact(country) AS countries,
       round(avg(height), 1) AS mean_height_m,
       round(median(area_m2)) AS median_m2
FROM eubucco
WHERE construction_year BETWEEN 1800 AND toYear(today())
GROUP BY decade
ORDER BY decade;
