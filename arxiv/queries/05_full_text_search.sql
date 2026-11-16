-- What the papers actually say. This is the point of keeping the source: the abstract never
-- mentions the software, the dataset or the proof technique, and the full contents do.
--
-- `hasToken` and not `position()`: the table carries a case-folded text index on `source`, and
-- hasToken is answered straight out of it without reading the column at all. It matches a whole
-- word, so this finds ClickHouse and clickhouse and not, say, `clickhouse-server` as one string.
-- LIKE, ILIKE, position() and match() do not read the index and go through all 149 GiB; for a
-- phrase, narrow with hasAllTokens first. See the note on the index in arxiv_text.sql.
SELECT p.id, p.title, p.primary_category, p.created
FROM arxiv_text AS t
JOIN arxiv_papers AS p ON p.id = t.id
WHERE t.format = 'latex'
  AND hasToken(t.source, 'ClickHouse')
ORDER BY p.created DESC LIMIT 1000;
