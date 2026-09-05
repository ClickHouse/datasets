-- 28.7 M Hacker News posts with 384-dimensional all-MiniLM-L6-v2 sentence embeddings and an HNSW index.
ATTACH TABLE datasets.hackernews_vectors UUID 'c172362f-3562-5bf3-b8dc-d535c36c5579'
(
    id Int32,
    doc_id Int32,
    text String,
    vector Array(Float32),
    node_info Tuple(start Nullable(UInt64), end Nullable(UInt64)),
    metadata String,
    type Enum8('story' = 1, 'comment' = 2, 'poll' = 3, 'pollopt' = 4, 'job' = 5),
    by LowCardinality(String),
    time DateTime,
    title String,
    post_score Int32,
    dead UInt8,
    deleted UInt8,
    length UInt32,
    INDEX vector_index vector TYPE vector_similarity('hnsw', 'cosineDistance', 384, 'bf16', 64, 512)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
