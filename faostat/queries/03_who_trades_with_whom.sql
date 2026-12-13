-- The detailed trade matrix: who sells what to whom, by value.
--
-- `TM` is the largest domain here - 52 million rows - and the only one that reports two
-- countries. Both are in `dims`, under FAO's own column names, and `area` is empty: the file has
-- no single reporting area and inventing one would be a lie about the source.
--
-- The unit is thousands of dollars, which `unit` says and the division has to respect. Both
-- country codes are filtered below 5000 so the regional aggregates do not enter, and 351 is
-- excluded for the reason in 04_the_aggregate_trap.sql.
SELECT
    dims['Reporter Countries'] AS exporter,
    dims['Partner Countries'] AS importer,
    round(sum(value) / 1e6, 1) AS usd_billions
FROM faostat_observations
WHERE dataset = 'TM' AND element = 'Export value' AND year = 2022
  AND toUInt32OrZero(dims['Reporter Country Code']) < 5000
  AND toUInt32OrZero(dims['Partner Country Code']) < 5000
  AND dims['Reporter Country Code'] != '351' AND dims['Partner Country Code'] != '351'
GROUP BY exporter, importer
ORDER BY usd_billions DESC
LIMIT 1000;
