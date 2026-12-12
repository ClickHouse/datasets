-- The US share of world production, by commodity and decade, where the workbook carries both.
SELECT commodity, intDiv(year, 10) * 10 AS decade,
       round(100 * sumIf(value, statistic IN ('Production', 'Primary production', 'Mine production'))
                 / sumIf(value, statistic IN ('World production', 'World mine production')), 1) AS us_pct_of_world
FROM usgs_minerals_series
WHERE series = 'ds140' AND commodity IN ('Copper', 'Gold', 'Lead', 'Zinc', 'Silver', 'Molybdenum', 'Iron ore')
GROUP BY commodity, decade
HAVING us_pct_of_world > 0
ORDER BY commodity, decade
FORMAT Chart
SETTINGS chart_x = 'decade', chart_y = 'us_pct_of_world', chart_series = 'commodity';
