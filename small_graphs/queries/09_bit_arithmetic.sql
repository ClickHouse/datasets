-- The adjacency matrix is a 55-bit integer. Here is how to read it, and the trap in doing so.
--
-- Bit j(j-1)/2 + i is the edge (i, j) for i < j. So the matrix can be printed straight out of
-- SQL: this draws the Petersen graph's, ten rows of ten characters, from one UInt64.
WITH 3378587603080 AS petersen, 10 AS n,
     (i, j) -> bitTest(petersen, if(i < j, intDiv(j * (j - 1), 2) + i, intDiv(i * (i - 1), 2) + j)) AS adj
SELECT row AS vertex,
       arrayStringConcat(arrayMap(col -> if(col = row, '.', if(adj(row, col), '#', ' ')),
                                  range(n)), '') AS matrix,
       -- c != row matters: adj(i, i) would read the bit of the pair (i, i), which is some
       -- other vertex pair's bit and not a self-loop.
       length(arrayFilter(c -> c != row AND adj(row, c), range(n))) AS degree
FROM (SELECT arrayJoin(range(n)) AS row)
ORDER BY vertex;

-- **And the trap.** These are *labelled* bits, and the labelling is the one nauty's `geng`
-- chose - a canonical form that puts the low-degree vertices first. So a bit test is not an
-- isomorphism-invariant question, and asking one gives a surprising answer:
--
-- exactly one graph on each n has an edge between vertex 0 and vertex 1, and it is the
-- complete graph. In every other graph on n vertices, geng's labelling has arranged for
-- vertex 0 and vertex 1 not to be adjacent.
--
-- Use the bits for what they are: the adjacency matrix of this particular drawing, and
-- `bitCount` for the edge count. For "does this graph contain a triangle", the column is
-- `triangles`, which is about the graph rather than about the labelling.
SELECT n,
       count() AS graphs,
       countIf(bitTest(code, 0)) AS vertex_0_adjacent_to_1,
       any(if(bitTest(code, 0), g6, NULL)) AS which_one,
       max(if(bitTest(code, 0), edges, 0)) AS its_edges,
       intDiv(n * (n - 1), 2) AS all_possible_edges
FROM small_graphs
WHERE n >= 3
GROUP BY n
ORDER BY n;
