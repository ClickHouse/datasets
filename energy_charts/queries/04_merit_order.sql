-- The merit order, measured rather than drawn. Bucket German quarter-hours by how much wind and
-- solar was on the system and watch the day-ahead price fall: renewables bid at near-zero
-- marginal cost and push the expensive plant off the top of the stack.
SELECT intDiv(toUInt32(renewables), 5000) * 5 AS wind_and_solar_gw,
       count() AS intervals,
       round(avg(price)) AS mean_price_eur_mwh,
       round(quantile(0.5)(price)) AS median_price,
       round(100 * countIf(price < 0) / count(), 2) AS pct_negative
FROM (
    SELECT p.time AS time, p.price AS price,
           sumIf(e.value, e.series IN ('wind_onshore', 'wind_offshore', 'solar')) AS renewables
    FROM energy_charts_price p
    INNER JOIN energy_charts e ON e.time = p.time
    WHERE p.bidding_zone = 'DE-LU' AND e.country = 'de' AND toYear(p.time) >= 2023
    GROUP BY time, price
)
GROUP BY wind_and_solar_gw
ORDER BY wind_and_solar_gw;
