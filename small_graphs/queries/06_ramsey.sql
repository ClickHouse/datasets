-- R(3,3) = 6 and R(3,4) = 9, read straight off the table.
--
-- The Ramsey number R(s,t) is the smallest n such that every graph on n vertices contains
-- either a clique of size s or an independent set of size t. Below it there is a counterexample
-- and at it there is none, so the number is the first n where this count falls to zero.
--
-- The 2-colouring version is the same statement: a graph and its complement are the two
-- colours. R(3,3) = 6 is the "party problem" - among six people some three are mutual friends
-- or some three are mutual strangers - and the unique witness that five is not enough is the
-- pentagon.
SELECT n,
       countIf(max_clique < 3 AND max_independent_set < 3) AS avoids_3_3,
       countIf(max_clique < 3 AND max_independent_set < 4) AS avoids_3_4,
       countIf(max_clique < 4 AND max_independent_set < 4) AS avoids_4_4
FROM small_graphs
GROUP BY n
ORDER BY n;
