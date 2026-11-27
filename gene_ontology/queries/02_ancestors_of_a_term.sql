-- Walking the ontology: every ancestor of "apoptotic process" (GO:0006915) up to the root, via
-- is_a and part_of, with a recursive CTE over go_terms.
WITH RECURSIVE ancestors AS
(
    SELECT id, name, 0 AS depth FROM datasets.go_terms WHERE id = 'GO:0006915'
    UNION ALL
    SELECT t.id, t.name, a.depth + 1
    FROM ancestors AS a
    INNER JOIN
    (
        SELECT g.id AS child, arrayJoin(arrayConcat(g.is_a, arrayMap(r -> r.target, arrayFilter(r -> r.type = 'part_of', g.relationships)))) AS parent
        FROM datasets.go_terms AS g
    ) AS e ON e.child = a.id
    INNER JOIN datasets.go_terms AS t ON t.id = e.parent
    WHERE a.depth < 20
)
SELECT DISTINCT id, name, min(depth) AS depth
FROM ancestors
GROUP BY id, name
ORDER BY depth;
