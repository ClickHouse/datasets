-- The same search across every Wikipedia at once.
--
-- No index, so this is a scan of the source text - but the sort key puts a wiki's articles
-- in one contiguous run, so narrowing by `wiki` or `namespace` costs almost nothing.
--
-- Restricted to articles, and to pages that are not redirects, which are a fifth of the
-- table and contain nothing but a #REDIRECT line.
SELECT lang,
       count() AS articles_mentioning,
       argMax(title, text_bytes) AS longest_such_article
FROM wikipedia
WHERE namespace = 0
  AND redirect = ''
  AND position(text, 'ClickHouse') > 0
GROUP BY lang
ORDER BY articles_mentioning DESC
LIMIT 25;
