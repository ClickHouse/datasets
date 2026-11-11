-- The six tables and the dump they came from.
--
-- Everything except the ledger is a snapshot of Wikidata on one morning, replaced whole each
-- week, so one `dump` covers all of it. Wikidata remakes the dump every two or three days; this
-- takes one a week, because a hundred gigabytes and seven hours of JSON is not worth a day and
-- a half of freshness.
SELECT generated AS dump_made, table, rows, loaded_at
FROM wikidata_dumps FINAL
WHERE dump = (SELECT argMax(dump, loaded_at) FROM wikidata_dumps FINAL)
ORDER BY rows DESC;
