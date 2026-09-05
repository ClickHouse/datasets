-- Snapshots of the front-page rankings (top, new, best, ask, show, job) taken every ~30 seconds.
ATTACH TABLE datasets.hackernews_top UUID '7839ed07-f4e7-56a7-b4b0-43288acf8cce'
(
    update_time DateTime DEFAULT now(),
    type Enum8('top' = 1, 'new' = 2, 'best' = 3, 'ask' = 4, 'show' = 5, 'job' = 6),
    ids Array(UInt32)
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(update_time)
ORDER BY (type, update_time)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
