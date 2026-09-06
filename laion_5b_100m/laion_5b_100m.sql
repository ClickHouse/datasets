-- 100 million image-text pairs from LAION-5B with CLIP ViT-L/14 image embeddings (768 dimensions).
ATTACH TABLE datasets.laion_5b_100m UUID 'c57b750f-7ae3-5483-8dce-e52c3bf7bd9b'
(
    id UInt32,
    image_path String,
    caption String,
    NSFW Nullable(String) DEFAULT 'unknown',
    similarity Float32,
    LICENSE Nullable(String),
    url String,
    key String,
    status LowCardinality(String),
    width Int32,
    height Int32,
    original_width Int32,
    original_height Int32,
    exif Nullable(String),
    md5 String,
    vector Array(Float32) CODEC(NONE)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
