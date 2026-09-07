-- A daily mini-crawl of the top 1 million websites (Tranco list): the curl transcript and the raw HTML of the front page.
ATTACH TABLE datasets.minicrawl UUID '86d10f50-6c7f-5fea-a3f8-60610670df40'
(
    date Date,
    rank UInt32,
    domain String,
    log String CODEC(ZSTD(6)),
    content String CODEC(ZSTD(6))
)
ENGINE = ReplacingMergeTree
ORDER BY (domain, date)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 3600;
