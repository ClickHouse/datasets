-- Real prices over a century: each commodity's unit value in constant 1998 dollars, the first decade against the last.
SELECT commodity,
       round(avgIf(value, year BETWEEN 1900 AND 1909)) AS usd98_per_t_1900s,
       round(avgIf(value, year BETWEEN 2010 AND 2019)) AS usd98_per_t_2010s,
       round(usd98_per_t_2010s / usd98_per_t_1900s, 3) AS ratio
FROM usgs_minerals_series
WHERE series = 'ds140' AND statistic = 'Unit value' AND unit IN ('98$/t', '98 $/t')
GROUP BY commodity
HAVING usd98_per_t_1900s > 0 AND usd98_per_t_2010s > 0
ORDER BY ratio;
