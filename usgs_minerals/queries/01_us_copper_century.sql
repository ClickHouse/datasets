-- A century of American copper: primary production, imports and apparent consumption, every tenth year.
SELECT year,
       sumIf(value, statistic = 'Primary production') AS primary_production_t,
       sumIf(value, statistic = 'Imports') AS imports_t,
       sumIf(value, statistic = 'Apparent consumption') AS apparent_consumption_t,
       sumIf(value, statistic = 'Unit value' AND unit = '98$/t') AS price_1998_usd_per_t
FROM usgs_minerals_series
WHERE series = 'ds140' AND commodity = 'Copper' AND year % 10 = 0
GROUP BY year
ORDER BY year;
