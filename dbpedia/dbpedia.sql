-- 1 million Wikipedia/DBpedia articles with OpenAI text-embedding-3-large (1536-dim) embeddings,
-- with a vector similarity (HNSW) index for approximate nearest neighbour search.
ATTACH TABLE datasets.dbpedia UUID '8380e2b2-9193-5c21-a3a8-4c02977ca352'
(
    id String,
    title String,
    text String,
    vector Array(Float32) CODEC(NONE),
    INDEX vector_index vector TYPE vector_similarity('hnsw', 'cosineDistance', 1536, 'bf16', 64, 512)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
