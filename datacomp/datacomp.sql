-- DataComp CommonPool, xlarge: 12.8 billion image-text pairs from Common Crawl, with CLIP scores.
--
-- DataComp (mlfoundations/datacomp_xlarge on Hugging Face, CC BY 4.0) is the candidate pool of
-- the DataComp benchmark: every <img> with alt text that its pipeline found in Common Crawl
-- 2014-2022, after NSFW filtering, face detection and deduplication against the evaluation sets.
-- One row per pair: the image URL, its caption, the image size, how well two CLIP models think
-- caption and image agree, and where the faces are. The images themselves are not here - only
-- their URLs, which is what the dataset distributes - and many of the URLs are dead by now.
--
--     SELECT domain, count() AS images, round(avg(clip_l14_similarity_score), 3) AS l14
--     FROM datasets.datacomp
--     GROUP BY domain ORDER BY images DESC LIMIT 20
--
-- The per-sample CLIP embeddings (the `.npz` files beside each Parquet file) are not loaded.
ATTACH TABLE datasets.datacomp UUID '96ac9e20-e30d-58ca-b99e-0325905d4939'
(
    -- The host of `url` without a leading 'www.' - the image's host, which is often a CDN
    -- ('i.pinimg.com') rather than the site the page was on.
    domain String,
    url String,                                 -- the image
    text String,                                -- the caption: the alt text of the <img>
    uid String,                                 -- DataComp's identifier, 32 hex digits
    original_width UInt32,
    original_height UInt32,
    clip_b32_similarity_score Float32,          -- cosine similarity, OpenAI CLIP ViT-B/32
    clip_l14_similarity_score Float32,          -- cosine similarity, OpenAI CLIP ViT-L/14
    -- Detected faces as [x1, y1, x2, y2] in fractions of the image size; [] when none. DataComp
    -- blurs these regions in the images it serves.
    face_bboxes Array(Array(Float64)),
    sha256 String,                              -- of the image bytes as DataComp downloaded them, hex

    -- Full-text search over the captions, case-insensitively: `hasToken(text, 'Word')`,
    -- `hasAllTokens`, `hasAnyTokens`. LIKE and position() do not use it.
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1
)
ENGINE = MergeTree
-- No PARTITION BY (see the top-level README). By host, then image: one site's images are one range.
ORDER BY (domain, url)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
