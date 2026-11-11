-- The eight tables, and the two dumps they came from.
--
-- The MediaWiki tables are monthly and the structured data weekly, so the two halves can be a
-- few weeks apart; `source` says which is which. Everything is replaced whole on each run.
SELECT source, dump, generated, table, rows, loaded_at
FROM commons_dumps FINAL
ORDER BY source, generated DESC, rows DESC
LIMIT 20;
