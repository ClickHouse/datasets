-- The adjacency matrix is a 55-bit integer. Here is how to read it.
-- Query 13 is about the trap in doing so.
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
