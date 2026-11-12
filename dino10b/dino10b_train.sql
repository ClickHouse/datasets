-- The 99-million-vector training split, for indexes that need to be trained before they are
-- built - IVF centroids, product quantisation codebooks, learned partitions.
--
-- Disjoint from both the base vectors and the queries. Using the base vectors to train an
-- index that is then scored on the same base vectors is the classic way to report a recall
-- nobody else can reproduce, which is why the benchmark ships this separately.
ATTACH TABLE datasets.dino10b_train UUID '34dbaf86-6df7-5b47-94fd-2da115513c1d'
(
    id UInt32,                              -- 0 to 98,999,999
    vector Array(UInt8) CODEC(NONE)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
