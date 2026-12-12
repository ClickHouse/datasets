-- Real GDP growth, every year since 1930, which is the series the business cycle is defined on.
--
-- `A191RL` is the percent change in real GDP from the preceding period - BEA computes it rather
-- than leaving you to, because a chained-dollar series cannot be differenced naively. The
-- Depression, the war, 2008 and 2020 are all visible in one column.
--
-- `freq = 'A'` is not optional. The same series is published annually and quarterly and they are
-- rows of this table, not of different tables; without the filter you get the annual rate of a
-- quarter interleaved with the annual figure for the year it is in.
SELECT
    toUInt16(period) AS year,
    round(value, 1) AS real_gdp_growth_pct
FROM bea_observations
WHERE series = 'A191RL' AND freq = 'A'
ORDER BY date
FORMAT Chart;
