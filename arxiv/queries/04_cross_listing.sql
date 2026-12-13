-- Which fields talk to each other, by cross-listing. A paper filed in both cs.LG and stat.ML is
-- one edge; the heaviest pairs are where two communities genuinely overlap.
--
-- The pairs are built from the array, not from two arrayJoins. Writing
-- `splitByChar('.', arrayJoin(categories))[1] AS a, splitByChar('.', arrayJoin(categories))[1] AS b`
-- reads as "every category against every category", and it is not: ClickHouse evaluates one
-- arrayJoin and both columns get the same value, so `a != b` is false for every row and the
-- query returned nothing at all - from 1,598,408 papers that do carry more than one category.
WITH arrayDistinct(arrayMap(c -> splitByChar('.', c)[1], categories)) AS fields
SELECT pair.1 AS field_a, pair.2 AS field_b, count() AS papers
FROM arxiv_papers
ARRAY JOIN arrayFilter(p -> p.1 < p.2,
                       arrayFlatten(arrayMap(x -> arrayMap(y -> (x, y), fields), fields))) AS pair
WHERE length(fields) > 1
GROUP BY field_a, field_b
ORDER BY papers DESC
LIMIT 1000;
