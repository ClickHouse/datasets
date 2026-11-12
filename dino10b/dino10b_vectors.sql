-- Ten billion DINOv2 patch descriptors: the largest public vector-search benchmark there is.
--
-- Meta's FAIR lab ran DINOv2 ViT-L/14 over the Creative Commons images of YFCC100M, kept the
-- patch-level descriptors rather than one vector an image, and quantised each to 1024 bytes.
-- Ten billion of them, with a hundred thousand held-out queries and exact k=10 ground truth at
-- sixteen scales, so that an approximate index can be scored rather than admired.
--
--     -- The ten nearest neighbours of query 0, by brute force over the first million vectors.
--     SELECT id, L2Distance(v.vector, q.vector) AS d
--     FROM datasets.dino10b_vectors AS v, datasets.dino10b_queries AS q
--     WHERE q.id = 0 AND v.id < 1000000
--     ORDER BY d LIMIT 10
--
-- **The subsets are prefixes.** The benchmark's sixteen scales - a hundred thousand up to ten
-- billion - are not separate files: the n-vector subset is `WHERE id < n`, and
-- dino10b_ground_truth has the right answers for each. That is why `id` is the sort key and
-- why it is the position in the source rather than anything meaningful.
--
-- **The vector is bytes, and that is the dataset.** The descriptors were byte-quantised by the
-- authors; this is not a storage choice made here, and there is no float version to go back
-- to. Distances are L2 on the bytes, which is what the published ground truth was computed
-- with. ClickHouse's distance functions take the UInt8 array directly.
ATTACH TABLE datasets.dino10b_vectors UUID 'ffb209a3-f3ad-559e-8a50-1a3897febcc0'
(
    id UInt64,                              -- position in the global order, 0 to 9,999,999,999
    -- 1024 dimensions, one byte each. CODEC(NONE) because quantised descriptors are as close
    -- to random bytes as makes no difference: LZ4 returned under a percent on a sample and
    -- cost processor time on every read and every write of ten terabytes.
    vector Array(UInt8) CODEC(NONE)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
