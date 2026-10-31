-- The simplest full-text question: how many log lines mention a token, out of fifty billion.
--
-- Served entirely from the text index - EXPLAIN indexes = 1 shows ReadFromTextIndexCount and no
-- MergeTree read at all. Writing lower(Body) here instead would hide the column behind a
-- function and read every byte of every body.
SELECT count()
FROM datasets.textbench
WHERE hasToken(Body, 'timeout');
