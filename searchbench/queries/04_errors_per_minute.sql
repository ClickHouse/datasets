-- Lines mentioning an error, per minute across the day. SearchBench Q61.
SELECT toStartOfMinute(Timestamp) AS minute, count() AS cnt
FROM searchbench
WHERE hasToken(Body, 'error')
GROUP BY minute
ORDER BY minute;
