-- How often checkout fails, counted as a phrase rather than as three words that happen to co-occur.
--
-- SearchBench Q11. The index stores token positions, so matchPhrase() is answered from it:
-- EXPLAIN indexes = 1 shows the text index condition `mode: All; tokens: [...]` and a filter
-- read straight from the index, not a scan of the bodies.
SELECT count()
FROM searchbench
WHERE matchPhrase(Body, 'failed to place order');
