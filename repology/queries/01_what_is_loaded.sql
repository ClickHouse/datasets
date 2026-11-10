-- The fourteen tables and the morning they came from.
--
-- Everything except the ledger itself is a snapshot of Repology's database, replaced whole
-- each day, so one `dump` value covers all of it and there is no partial state to reason
-- about: either a table came from today's dump or the load failed and it came from
-- yesterday's, and this says which.
SELECT generated AS dump_made, table, rows, loaded_at
FROM repology_snapshot FINAL
WHERE dump = (SELECT argMax(dump, loaded_at) FROM repology_snapshot FINAL)
ORDER BY rows DESC;
