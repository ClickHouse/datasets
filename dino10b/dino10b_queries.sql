-- The hundred thousand held-out query vectors the benchmark is scored on.
--
--     SELECT id, length(vector) FROM datasets.dino10b_queries LIMIT 1
--
-- Same shape as dino10b_vectors and drawn the same way, but not in it: these are the queries,
-- and dino10b_ground_truth gives each one's true ten nearest neighbours at every subset size.
ATTACH TABLE datasets.dino10b_queries UUID '1320cce9-cd41-59d6-9aa3-e47b789a279c'
(
    id UInt32,                              -- 0 to 99,999
    vector Array(UInt8) CODEC(NONE)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
