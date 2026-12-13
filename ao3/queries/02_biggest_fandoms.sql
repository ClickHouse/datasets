-- The biggest fandoms by works, with how many words their fans wrote.
--
-- A work's fandom tag may be a synonym (a non-canonical tag with a merger_id); it is folded into
-- its canonical tag here, which is how AO3's own fandom pages count. cached_count on the tag is
-- AO3's own approximate count, for comparison.
WITH fandoms AS
(
    SELECT id, if(merger_id IS NULL, id, assumeNotNull(merger_id)) AS canonical_id
    FROM ao3_tags
    WHERE type = 'Fandom'
)
SELECT
    c.name AS fandom,
    uniqExact(w.work_number) AS works,
    sum(w.word_count) AS words,
    c.cached_count AS ao3_count
FROM ao3_works AS w
ARRAY JOIN w.tags AS tag
INNER JOIN fandoms AS f ON f.id = tag
INNER JOIN ao3_tags AS c ON c.id = f.canonical_id
GROUP BY fandom, ao3_count
ORDER BY works DESC
LIMIT 1000;
