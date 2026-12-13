-- World copper mine production by country (DS896): the top producers, every five years.
SELECT country,
       sumIf(value, year = 1990) AS t1990, sumIf(value, year = 1995) AS t1995,
       sumIf(value, year = 2000) AS t2000, sumIf(value, year = 2005) AS t2005,
       sumIf(value, year = 2010) AS t2010
FROM usgs_minerals_series
WHERE series = 'ds896' AND commodity = 'Copper' AND statistic = 'Mine: Total' AND country NOT IN ('World', 'Total') AND country NOT ILIKE '%total%'
GROUP BY country
ORDER BY t2010 DESC
LIMIT 1000;
