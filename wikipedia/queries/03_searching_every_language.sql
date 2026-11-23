-- The same search across every Wikipedia at once.
--
-- `hasToken` reads the full-text index on `text`, so of 133 GiB of compressed source this
-- reads a few megabytes: only the granules whose pages contain the word. `position()` or
-- `LIKE` would get the same answer by scanning all of it. The index folds case, so this
-- also finds "CLICKHOUSE" and "clickhouse"; it matches whole words, so not "ClickHouseDB".
--
-- Restricted to articles, and to pages that are not redirects, which are a fifth of the
-- table and contain nothing but a #REDIRECT line.
SELECT lang,
       count() AS articles_mentioning,
       argMax(title, text_bytes) AS longest_such_article
FROM wikipedia
WHERE namespace = 0
  AND redirect = ''
  AND hasToken(text, 'ClickHouse')
GROUP BY lang
ORDER BY articles_mentioning DESC;
