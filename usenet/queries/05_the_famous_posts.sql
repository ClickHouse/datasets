-- Searching the first decade. The archive contains the origins of a lot of computing culture;
-- this is the shape of a full-text query over it.
SELECT toYear(date) AS year, newsgroup, `from`, subject
FROM usenet_articles
WHERE date > '1979-01-01'
  AND (subject ILIKE '%linux%' OR body ILIKE '%Linus Benedict Torvalds%')
ORDER BY date
LIMIT 1000;
