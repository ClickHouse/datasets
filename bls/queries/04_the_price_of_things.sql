-- What a pound of coffee, a dozen eggs and a gallon of petrol actually cost, in dollars.
--
-- The `ap` survey is the one part of the CPI programme that publishes prices rather than index
-- numbers, for about two hundred everyday items. It is the readable half of the inflation story:
-- an index of 321.9 means nothing to anybody and $6.23 for a dozen eggs means something to
-- everybody.
--
-- `ap` publishes no annual average - unlike the index series it has no M13 - so the year is the
-- mean of its months, which is also why `date IS NOT NULL` is not needed here. `area_code =
-- '0000'` is the U.S. city average; the same items are published for twenty-three metropolitan
-- areas beside it, and without this filter each item appears two dozen times.
SELECT
    s.label AS item,
    round(avgIf(o.value, o.year = 2015), 2) AS price_2015,
    round(avgIf(o.value, o.year = 2025), 2) AS price_2025,
    round((avgIf(o.value, o.year = 2025) / avgIf(o.value, o.year = 2015) - 1) * 100) AS change_pct
FROM bls_observations AS o
INNER JOIN bls_series AS s ON s.series_id = o.series_id
WHERE o.survey = 'ap' AND o.year IN (2015, 2025) AND s.attrs['area_code'] = '0000'
GROUP BY item
HAVING price_2015 > 0 AND price_2025 > 0
ORDER BY change_pct DESC
LIMIT 30;
