-- The identity that proves the enumeration is complete.
--
-- An unlabelled graph on n vertices stands for n!/|Aut(G)| labelled ones - that is the
-- orbit-stabiliser theorem. And the labelled graphs on n vertices are just the subsets of the
-- C(n,2) possible edges, so there are exactly 2^C(n,2) of them.
--
-- Summing the first over every row of this table therefore has to give exactly the second. One
-- missing graph, one duplicate, or one wrong group order and it would not. For n = 11 that is
-- 36,028,797,018,963,968 = 2^55, recovered from a billion rows.
SELECT n,
       count() AS unlabelled,
       sum(intDiv(toUInt64(factorial(n)), toUInt64(automorphisms))) AS labelled,
       bitShiftLeft(toUInt64(1), intDiv(n * (n - 1), 2)) AS two_to_the_pairs,
       labelled = two_to_the_pairs AS agrees
FROM small_graphs
GROUP BY n
ORDER BY n;
