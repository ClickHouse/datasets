-- Mauna Loa reads higher than the global marine-surface average, and the gap is the
-- hemisphere: the emissions are in the north, and air takes about a year to cross the equator.
-- With the seasonal cycle removed the gap was about half a ppm in the 1980s and is about 1.7
-- now - it has grown with the emissions that cause it. The first three years are close to
-- zero because the early global network leaned heavily on a few sites.
SELECT
    toYear(m.month) AS year,
    round(avg(m.trend), 2) AS mauna_loa,
    round(avg(g.trend), 2) AS global,
    round(avg(m.trend - g.trend), 2) AS gap,
    bar(avg(m.trend - g.trend), 0, 2, 30) AS chart
FROM noaa_gml_monthly AS m
INNER JOIN noaa_gml_monthly AS g ON g.month = m.month AND g.gas = 'co2' AND g.site = 'global'
WHERE m.gas = 'co2' AND m.site = 'mlo'
GROUP BY year
ORDER BY year;
