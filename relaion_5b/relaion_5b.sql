-- Re-LAION-5B research-safe: 5.3 billion image URLs with their alt-text captions, the 2024 release of
-- LAION-5B with links to suspected child sexual abuse material removed (lists from IWF and C3P) and
-- most NSFW images removed as well (punsafe > 0.45).
--
-- Three Hugging Face repositories, loaded in full at pinned revisions, told apart by `subset`:
-- laion/relaion2B-en-research-safe ('en'), laion/relaion2B-multi-research-safe ('multi') and
-- laion/relaion1b-nolang-research-safe ('nolang'). Links and metadata only: LAION never distributed
-- the images, and this release has no embeddings.
--
--     SELECT language, count() AS images, round(avg(similarity), 3) AS clip_similarity
--     FROM datasets.relaion_5b
--     GROUP BY language ORDER BY images DESC
ATTACH TABLE datasets.relaion_5b UUID '0795f2bc-0c1a-5b0c-ad3b-8dc2d9b77053'
(
    -- The host of `url` without a leading 'www.' (see lib/hf-import.sh, hf_domain_sql).
    domain String,
    url String,                                 -- the image, as Common Crawl found it in 2014-2021
    caption String,                             -- the <img> alt text it was paired with
    subset LowCardinality(String),              -- 'en', 'multi' or 'nolang': which release it is from
    -- The caption's language: 'en' for the en subset, the detected language (LANGUAGE) for multi,
    -- '' for nolang, whose captions had no detectable language.
    language LowCardinality(String),
    similarity Nullable(Float32),               -- CLIP cosine similarity of the image and the caption
    punsafe Float32,                            -- LAION's NSFW detector's probability; all <= 0.45 here
    pwatermark Float32,                         -- LAION's watermark detector's probability
    hash Int64,                                 -- LAION's hash of the sample, unique in each subset
    -- The sample's id in LAION's img2dataset run: shard * 10,000 + position, ten digits zero-padded
    -- in the source ('0598010672'). leftPad(toString(key), 10, '0') gives it back.
    key UInt32,
    -- What happened when LAION downloaded the image: 'success', 'failed_to_download' or
    -- 'failed_to_resize'. The columns below are NULL exactly when it is not 'success'.
    status LowCardinality(String),
    error_message Nullable(String),             -- 'HTTP Error 404: Not Found'; NULL on success
    width Nullable(UInt32),                     -- of LAION's resized copy
    height Nullable(UInt32),
    original_width Nullable(UInt32),            -- of the image as downloaded
    original_height Nullable(UInt32),
    exif Nullable(String),                      -- JSON of the image's EXIF tags, '{}' when none
    md5 Nullable(String),                       -- of LAION's resized copy, hex

    -- Full-text search over captions, case-insensitively: hasToken(caption, 'word'),
    -- hasAllTokens(caption, 'two words'), hasAnyTokens. LIKE does not use it.
    INDEX caption_text(caption) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(caption)) GRANULARITY 1
)
ENGINE = MergeTree
-- No PARTITION BY (see the top-level README). By site, then image: one website's images are one range.
ORDER BY (domain, url)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
