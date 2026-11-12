-- The cages: for each degree and girth, the smallest regular graph that achieves them.
--
-- A (k,g)-cage is the smallest k-regular graph of girth g. They are rare, beautiful and mostly
-- unique: the (3,3)-cage is K4, the (3,4)-cage is K(3,3), the (3,5)-cage is the Petersen
-- graph, and the (3,6)-cage is the Heawood graph on fourteen vertices - which is past the end
-- of this table, so the rows here are the cages that fit in eleven vertices and nothing more.
-- Every one of them is unique, which is the `cages = 1` column.
--
-- Two passes, because "how many graphs achieve the minimum" cannot be asked in the same
-- aggregation that finds the minimum: the inner query finds the smallest n for each (k, g),
-- the outer counts the graphs at that n.
WITH smallest AS (
    SELECT max_degree AS k, girth AS g, min(n) AS smallest_n
    FROM small_graphs
    WHERE regular = 1 AND girth >= 3 AND components = 1 AND max_degree >= 3
    GROUP BY k, g
)
SELECT s.k AS k,
       s.g AS g,
       s.smallest_n AS vertices,
       count() AS cages,
       any(g.g6) AS example,
       max(g.automorphisms) AS most_symmetric
FROM small_graphs AS g
INNER JOIN smallest AS s
    ON s.k = g.max_degree AND s.g = g.girth AND s.smallest_n = g.n
WHERE g.regular = 1 AND g.girth >= 3 AND g.components = 1 AND g.max_degree >= 3
GROUP BY k, g, vertices
ORDER BY k, g;
