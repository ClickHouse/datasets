-- What the papers actually say. This is the point of keeping the source: the abstract never
-- mentions the software, the dataset or the proof technique, and the full contents do.
SELECT p.id, p.title, p.primary_category, p.created
FROM arxiv_text AS t
JOIN arxiv_papers AS p ON p.id = t.id
WHERE t.format = 'latex'
  AND position(t.source, 'ClickHouse') > 0
ORDER BY p.created DESC LIMIT 1000;
