-- What is in here: every country, how far back it goes, and at what resolution.
-- Resolution is inferred rather than stated, because it changed under several countries when
-- Europe moved from hourly to quarter-hourly settlement.
SELECT country,
       min(time) AS first_hour,
       max(time) AS last_hour,
       -- Aliased series_count, not series: an alias is visible to the other expressions in
       -- the same SELECT and beats the column, so `uniqExact(series)` below would have been
       -- uniqExact of an aggregate.
       uniqExact(series) AS series_count,
       formatReadableQuantity(count()) AS total_rows,
       round(dateDiff('minute', min(time), max(time)) / (count() / uniqExact(series))) AS minutes_per_interval
FROM energy_charts
WHERE scope = 'country'
GROUP BY country
ORDER BY country;
