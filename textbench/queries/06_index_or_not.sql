-- The same question asked two ways, to show what the index is worth.
--
-- The first is served by the text index; the second cannot be, because wrapping the column in a
-- function hides it from index analysis, and it reads every body in the table. Run each with
-- EXPLAIN indexes = 1 in front: ReadFromTextIndexCount against Filter over ReadFromMergeTree.
SELECT count() FROM datasets.textbench WHERE hasToken(Body, 'timeout');          -- index
-- SELECT count() FROM datasets.textbench WHERE Body ILIKE '%timeout%';          -- full scan
