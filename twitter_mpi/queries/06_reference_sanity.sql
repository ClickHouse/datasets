-- What the five reference outputs look like, side by side. Every algorithm covers every vertex,
-- so each count is exactly 52,579,682; the ranges are what distinguish them.
--
-- `bfs` is distance in hops from vertex 420, with `inf` for the vertices it never reached - the
-- archive writes the largest Int64 there and this table stores infinity instead. The fraction
-- that is infinite is the share of the graph unreachable from one arbitrary starting account.
SELECT algorithm,
       count() AS vertices,
       countIf(isInfinite(value)) AS unreachable,
       round(min(value), 6) AS min_value,
       round(maxIf(value, NOT isInfinite(value)), 6) AS max_finite_value
FROM twitter_mpi_reference
GROUP BY algorithm
ORDER BY algorithm;
