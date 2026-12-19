-- LAION-400M, as cleaned in Re-LAION: 360.8 million image URLs with their captions and the CLIP ViT-B/32
-- embeddings (512 dimensions) of both the image and the caption.
--
-- The rows are exactly those of LAION's 2024 cleaned release, laion/relaion400m on Hugging Face,
-- which removed the links to suspected child sexual abuse material that LAION-400M (2021) contained.
-- That release has no embeddings, so each of its rows is found in the original release's files by
-- (url, caption, key), and the original's embeddings at that position come with it. An original row
-- the cleaned release does not have is never written. See populate/run.sh.
--
--     SELECT url, caption
--     FROM datasets.laion_400m
--     ORDER BY cosineDistance(image_embedding, (SELECT text_embedding FROM datasets.laion_400m WHERE id = 10000016))
--     LIMIT 1000
ATTACH TABLE datasets.laion_400m UUID 'a5dbff66-c63c-5e68-9020-9dd218ca7d9a'
(
    -- Where the row is in the original release: file * 10,000,000 + row within the file (files 0-409
    -- of ~1 M rows). The cleaned release dropped rows, so ids have gaps.
    id UInt64,
    url String,
    caption Nullable(String),                   -- the <img> alt text; never NULL here (see the README)
    NSFW LowCardinality(Nullable(String)),      -- 'UNLIKELY', 'UNSURE' or 'NSFW', from CLIP
    similarity Nullable(Float32),               -- CLIP cosine similarity of the image and the caption
    LICENSE LowCardinality(Nullable(String)),   -- a Creative Commons licence URL when the page declared one, else '?'
    shard_id UInt32,                            -- the img2dataset shard LAION downloaded it in
    key UInt16,                                 -- its position in the shard, 0-9999
    original_width UInt32,
    original_height UInt32,
    -- CLIP ViT-B/32, float16 in the source, so Float32 holds them exactly. Not normalised further.
    -- ZSTD(1): the float16-to-Float32 widening leaves thirteen zero bits per value, which it
    -- compresses 1.54x at almost no cost to a scan (measured on a million vectors).
    image_embedding Array(Float32) CODEC(ZSTD(1)),
    text_embedding Array(Float32) CODEC(ZSTD(1))
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
