-- LAION-400M: 400 million image-text pairs with CLIP ViT-B/32 image and text embeddings (512 dimensions).
ATTACH TABLE datasets.laion_400m UUID 'a5dbff66-c63c-5e68-9020-9dd218ca7d9a'
(
    id UInt64 COMMENT 'file number * 10 million + row within the file',
    url String,
    caption String,
    NSFW LowCardinality(String),
    similarity Float32,
    image_embedding Array(Float32) CODEC(NONE),
    text_embedding Array(Float32) CODEC(NONE)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
