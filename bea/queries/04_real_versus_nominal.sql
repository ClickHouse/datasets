-- Real and nominal GDP, and the year they cross.
--
-- `A191RC` is GDP in current dollars and `A191RX` the same thing in chained 2017 dollars, so the
-- two are equal in 2017 by construction, real is larger before it and smaller after. Seeing that
-- cross is the quickest check that you have the two series the right way round - and the gap
-- between them is the price level, which is the third series here.
SELECT
    toUInt16(n.period) AS year,
    round(n.value / 1000000, 2) AS nominal_trillions,
    round(x.value / 1000000, 2) AS real_2017_trillions,
    round(n.value / x.value * 100, 1) AS implied_deflator
FROM bea_observations AS n
INNER JOIN bea_observations AS x
    ON x.series = 'A191RX' AND x.freq = n.freq AND x.period = n.period
WHERE n.series = 'A191RC' AND n.freq = 'A' AND toYear(n.date) >= 1990
ORDER BY n.date
FORMAT Chart
SETTINGS chart_y = 'nominal_trillions, real_2017_trillions';
