-- Which groups were crossposted together: the pairs that shared the most traffic. A rough map
-- of which communities overlapped.
--
-- The pairs are built explicitly rather than with two `arrayJoin`s over the same array: identical
-- `arrayJoin` expressions are deduplicated into one, so they would advance in lockstep (a = b on
-- every row) instead of forming a cross product.
SELECT pair.1 AS group_a,
       pair.2 AS group_b,
       count() AS articles
FROM
(
    SELECT arrayJoin(arrayFlatten(arrayMap(
               i -> arrayMap(j -> (groups[i], groups[j]), range(i + 1, length(groups) + 1)),
               range(1, length(groups))))) AS pair
    FROM
    (
        SELECT arraySort(arrayDistinct(newsgroups)) AS groups
        FROM usenet_articles
        WHERE length(newsgroups) > 1 AND date > '1979-01-01'
    )
    WHERE length(groups) > 1
)
GROUP BY group_a, group_b
ORDER BY articles DESC
LIMIT 1000;
