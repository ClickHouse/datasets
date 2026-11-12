-- The image loader's ledger: one row per tarball read.
--
-- 3,921 tarballs across 28 Internet Archive items, between one and forty-seven gigabytes each.
-- This is what makes the load resumable - a run that dies, and over two days of transfer one
-- will, picks up at the tarball after the last one recorded here.
--
--     SELECT board, count() AS tarballs, formatReadableSize(sum(bytes)) AS downloaded,
--            formatReadableQuantity(sum(images)) AS images
--     FROM datasets.fourplebs_image_files FINAL GROUP BY board ORDER BY sum(bytes) DESC
ATTACH TABLE datasets.fourplebs_image_files UUID 'e3b720d3-b90b-5525-be2f-e6444bd719af'
(
    item String,                                -- '4plebs-org-image-dump-2024-01-part3'
    file String,                                -- 'pol-1714.tar.gz'
    board LowCardinality(String),
    bytes UInt64,                               -- the tarball, as downloaded
    images UInt64,                              -- rows it produced
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (item, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
