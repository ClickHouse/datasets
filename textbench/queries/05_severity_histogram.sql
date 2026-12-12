-- Errors over the day, ten minutes at a time: the time histogram behind every log dashboard.
SELECT toStartOfInterval(TimestampTime, INTERVAL 10 MINUTE) AS bucket,
       SeverityText,
       count() AS n
FROM textbench
WHERE hasToken(Body, 'timeout') AND SeverityNumber >= 13
GROUP BY bucket, SeverityText
ORDER BY bucket, n DESC
FORMAT Chart;
