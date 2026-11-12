-- The right answers: for each of the sixteen subset sizes, the true ten nearest neighbours of
-- each of the hundred thousand queries, computed exactly by brute force.
--
--     -- Recall@10 of some approximate result set, against the first million vectors.
--     SELECT countIf(neighbour IN (...)) / 10 FROM datasets.dino10b_ground_truth
--     WHERE subset = 1000000 AND query_id = 0
--
-- Sixteen scales from a hundred thousand to ten billion, each one a prefix of
-- dino10b_vectors - so `subset = n` goes with `WHERE id < n`. The neighbours are ids into
-- that table.
--
-- 16 x 100,000 x 10 = sixteen million rows, which is the whole point of the table: the
-- expensive part of a vector benchmark is knowing the truth, and somebody else has paid for
-- it on a supercomputer.
ATTACH TABLE datasets.dino10b_ground_truth UUID '8a0aea25-fb15-559a-87aa-d3da47b37057'
(
    subset UInt64,                          -- 100000 ... 10000000000
    query_id UInt32,                        -- 0 to 99,999
    rank UInt8,                             -- 1 (nearest) to 10
    neighbour UInt64                        -- dino10b_vectors.id
)
ENGINE = MergeTree
ORDER BY (subset, query_id, rank)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
