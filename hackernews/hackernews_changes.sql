-- Every version of every item observed by the live updater (the change history of Hacker News since 2024).
ATTACH TABLE datasets.hackernews_changes UUID '1358b05d-6c65-5f71-a307-8f6a6a2af442'
(
    update_time DateTime DEFAULT now(),
    id UInt32,
    deleted UInt8,
    type Enum8('story' = 1, 'comment' = 2, 'poll' = 3, 'pollopt' = 4, 'job' = 5),
    by LowCardinality(String),
    time DateTime,
    text String,
    dead UInt8,
    parent UInt32,
    poll UInt32,
    kids Array(UInt32),
    url String,
    score Int32,
    title String,
    parts Array(UInt32),
    descendants Int32
)
ENGINE = MergeTree
ORDER BY (id, update_time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
