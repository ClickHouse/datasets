-- How many queries were running at once, second by second. This is what the per-second explosion
-- table is for: without it the same answer is an interval join against seventy million rows.
SELECT
    toStartOfHour(sec) AS hour,
    round(avg(c)) AS avg_concurrent,
    max(c) AS peak_concurrent
FROM (SELECT sec, count() AS c FROM snowset_query_seconds GROUP BY sec)
GROUP BY hour ORDER BY hour
FORMAT Chart;
