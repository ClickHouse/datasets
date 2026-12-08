-- Traces in which the frontend logged a failure and the payment service also took part - a
-- self-join on TraceId, the part of SearchBench that TextBench does not have. SearchBench Q84.
--
-- The left side is narrowed by the text index; the right side by the sort key, since
-- ServiceName leads it. Over fifty billion rows this is the heaviest example here.
SELECT count(DISTINCT a.TraceId)
FROM searchbench AS a
INNER JOIN searchbench AS b ON a.TraceId = b.TraceId
WHERE a.TraceId != ''
  AND a.ServiceName = 'frontend' AND hasToken(a.Body, 'failed')
  AND b.ServiceName = 'payment';
