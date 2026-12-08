-- The latest hundred failed checkouts in the first six hours of the day - the "show me recent
-- matches" shape a log viewer issues. SearchBench Q71.
SELECT Timestamp, ServiceName, SeverityText, Body
FROM searchbench
WHERE matchPhrase(Body, 'failed to place order')
  AND Timestamp BETWEEN '2025-09-23 00:00:00' AND '2025-09-23 06:00:00'
ORDER BY Timestamp DESC
LIMIT 100;
