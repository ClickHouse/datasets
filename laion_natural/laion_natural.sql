-- LAION-Natural: CLIP image embeddings of 514 million natural photographs from Re-LAION-2B-en.
--
-- andropar/relaion2b-natural-embeddings on Hugging Face (Roth & Hebart, CCN 2025): the images of
-- Re-LAION-2B-en research-safe that a naturalness classifier scored above 0.7, each with a 768-dimension
-- CLIP image embedding. Loaded in full at a pinned revision. Every URL is one of relaion_5b's en subset,
-- and (domain, url) is the sort key of both, so captions and the rest join cheaply.
--
--     SELECT n.url, r.caption
--     FROM datasets.laion_natural AS n
--     INNER JOIN datasets.relaion_5b AS r ON r.domain = n.domain AND r.url = n.url AND r.subset = 'en'
--     WHERE n.domain = 'flickr.com'
ATTACH TABLE datasets.laion_natural UUID '146415ae-daca-5446-b3b9-27373e7cf7a0'
(
    -- The host of `url` without a leading 'www.', computed as relaion_5b computes it (lib/hf-import.sh).
    domain String,
    url String,
    natural_score Float32,                      -- the classifier's score, 0.7 to 1.0
    feature_row_id UInt64,                      -- the image's row in LAION's original LAION-2B-en embeddings
    -- 768 dimensions, unit length. The card names CLIP ViT-H/14, whose embeddings have 1,024; 768 is
    -- ViT-L/14's, the model of LAION-5B's own embeddings, and every value is a float16 widened to
    -- float32 as in those files. ZSTD(1) compresses the thirteen zero bits per value ~1.5x.
    embedding Array(Float32) CODEC(ZSTD(1))
)
ENGINE = MergeTree
-- As relaion_5b: one website's images are one range, and the two tables join along the key.
ORDER BY (domain, url)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
