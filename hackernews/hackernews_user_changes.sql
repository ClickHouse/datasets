-- Every version of every Hacker News profile that was observed: karma, about and the list of submissions over time.
-- Consecutive versions of `submitted` differ by an item or two and can be 130 KB each, so the column is compressed in
-- 16 MB blocks with a window as long: 390 GB of arrays take a few gigabytes. Read `submitted_count` when the number is enough.
-- Only that column: with such blocks in every column a merge of many parts needs a hundred gigabytes of memory.
ATTACH TABLE datasets.hackernews_user_changes UUID 'c25f8a9f-b277-5a24-871b-24e072adef6b'
(
    update_time DateTime DEFAULT now(),
    id String,
    created DateTime,
    karma Int32,
    about String,
    submitted Array(UInt32) CODEC(ZSTD(1, 24)) SETTINGS (max_compress_block_size = 16777216),
    submitted_count UInt32 DEFAULT length(submitted)
)
ENGINE = MergeTree
ORDER BY (id, update_time)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
