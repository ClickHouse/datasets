-- Which fields talk to each other, by cross-listing. A paper filed in both cs.LG and stat.ML is
-- one edge; the heaviest pairs are where two communities genuinely overlap.
SELECT least(a, b) AS field_a, greatest(a, b) AS field_b, count() AS papers
FROM (
    SELECT splitByChar('.', arrayJoin(categories))[1] AS a,
           splitByChar('.', arrayJoin(categories))[1] AS b,
           id
    FROM arxiv_papers WHERE length(categories) > 1
) WHERE a != b
GROUP BY field_a, field_b ORDER BY papers DESC LIMIT 25;
