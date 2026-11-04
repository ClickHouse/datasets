-- Full-text combined with the sort key, which is the query shape log search is actually made of:
-- one service, half an hour, two tokens that must both appear.
--
-- Two kinds of pruning at once - the primary key cuts to the granules for that service and
-- window, the text index cuts within them - which is why this is fast and query 03 is not.
SELECT Timestamp, ServiceName, SeverityText, Body
FROM datasets.textbench
WHERE ServiceName = 'checkout'
  AND hasAllTokens(Body, ['failed', 'order'])
  AND Timestamp >= '2025-09-23 00:00:00'
  AND Timestamp <  '2025-09-23 00:30:00'
ORDER BY Timestamp DESC
LIMIT 1000;
