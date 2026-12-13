-- Searching two million stories. `hasToken` reads the text index on `story`; LIKE, ILIKE and
-- position() do not and would read the column whole. See "Full-text search" in the top-level
-- README.
--
-- Dragons are a good probe: the word is not in the simple-vocabulary list the generator draws
-- from, so every dragon here arrived because the model put it there.
SELECT id, source, summary, substring(story, 1, 160) AS opening
FROM tinystories
WHERE hasToken(story, 'dragon')
ORDER BY id
LIMIT 1000;
