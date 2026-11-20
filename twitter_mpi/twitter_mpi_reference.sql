-- The reference outputs Graphalytics ships with the graph: what each of its five algorithms
-- should produce, one row per vertex per algorithm. 262,898,410 rows.
--
-- This is what makes the dataset self-checking. An implementation of PageRank or connected
-- components in SQL can be run against the edge table and joined to this to see whether it agrees,
-- which is a far better test than eyeballing the top twenty.
--
-- The parameters the reference runs used, from the dataset's own properties file: BFS from vertex
-- 420; CDLP with 10 iterations; PageRank with damping 0.85 and 10 iterations. LCC and WCC take
-- none. Reproducing the numbers means matching those exactly.
--
-- `value` is Float64 for all five, which is exact for every one of them: BFS distances are small,
-- and CDLP and WCC label vertices with identifiers below 2^53. The single exception is BFS's
-- marker for an unreachable vertex, which the files write as 9223372036854775807 - the largest
-- Int64, and not representable in a Float64. It is stored as `inf` instead, which is both exact
-- and what the number was standing in for.
ATTACH TABLE datasets.twitter_mpi_reference UUID '9bf5795e-723b-5511-a6eb-f188c92a0294'
(
    algorithm Enum8('bfs' = 1, 'cdlp' = 2, 'lcc' = 3, 'pr' = 4, 'wcc' = 5),
    vertex UInt32,
    value Float64 COMMENT 'bfs: hops from vertex 420, inf if unreachable. cdlp/wcc: a label. lcc: clustering coefficient. pr: PageRank'
)
ENGINE = MergeTree
ORDER BY (algorithm, vertex)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
