-- The merit order, measured. Bucket German hours by how much wind was blowing and watch the
-- day-ahead price fall: each 5 GW of wind takes a few euros off the clearing price. The zone is
-- 'LU' because the price is set for Germany and Luxembourg together, since October 2018.
SELECT intDiv(toUInt32(wind), 5000) * 5 AS wind_gw_bucket,
       count() AS hours,
       round(avg(price), 1) AS mean_eur_mwh,
       round(quantile(0.1)(price), 1) AS p10
FROM (
    SELECT time,
           maxIf(value, variable = 'price_day_ahead') AS price,
           sumIf(value, variable IN ('wind_onshore_generation_actual', 'wind_offshore_generation_actual')) AS wind
    FROM opsd
    WHERE country = 'DE' AND zone = 'LU'
    GROUP BY time
    HAVING countIf(variable = 'price_day_ahead') > 0 AND wind > 0
)
GROUP BY wind_gw_bucket
ORDER BY wind_gw_bucket;
