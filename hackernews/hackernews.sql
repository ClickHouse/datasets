-- Every Hacker News item (stories, comments, polls, jobs) in its latest observed version.
-- ReplacingMergeTree: query with FINAL (or accept a few duplicates) to get one row per id.
ATTACH TABLE datasets.hackernews UUID '44869355-545b-5c8a-9720-e2c32476673b'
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
ENGINE = ReplacingMergeTree(update_time)
PARTITION BY toYear(time)
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
