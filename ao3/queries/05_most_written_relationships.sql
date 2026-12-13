-- The most-written relationships. "/" is a romantic or sexual pairing, " & " a platonic one.
--
-- Synonyms are folded into their canonical tag. Relationship tags used fewer than five times have
-- their name redacted, but they are mostly synonyms of a canonical tag, which is still counted.
WITH canon AS
(
    SELECT id, if(merger_id IS NULL, id, assumeNotNull(merger_id)) AS canonical_id
    FROM ao3_tags
    WHERE type = 'Relationship'
)
SELECT
    t.name AS relationship,
    if(position(t.name, '/') > 0, 'romantic', 'platonic') AS kind,
    uniqExact(w.work_number) AS works,
    min(w.creation_date) AS first_work
FROM ao3_works AS w
ARRAY JOIN w.tags AS tag
INNER JOIN canon AS c ON c.id = tag
INNER JOIN ao3_tags AS t ON t.id = c.canonical_id
WHERE t.name != 'Redacted'
GROUP BY relationship, kind
ORDER BY works DESC
LIMIT 1000;
