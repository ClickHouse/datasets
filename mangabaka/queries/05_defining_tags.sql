-- The tags most often marked as defining a series, with where they sit in the tag tree.
--
-- Each tag on a series carries a weight: core, defining, recurrent, incidental, or unweighted.
-- The tree itself is in mangabaka_tags.
SELECT
    t.name AS tag,
    any(v.name_path) AS path,
    countIf(t.weight IN ('core', 'defining')) AS defining,
    count() AS applied,
    round(avgIf(s.rating, t.weight IN ('core', 'defining')), 1) AS avg_rating_where_defining
FROM mangabaka_series AS s
ARRAY JOIN tags_v2 AS t
INNER JOIN mangabaka_tags AS v ON v.id = t.id
WHERE s.state = 'active' AND NOT v.is_genre
GROUP BY tag
ORDER BY defining DESC
LIMIT 1000;
