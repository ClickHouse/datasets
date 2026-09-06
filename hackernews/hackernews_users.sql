-- Hacker News user profiles as observed by the live updater (latest version per user).
ATTACH TABLE datasets.hackernews_users UUID '5692166b-653a-54d4-80ce-a5bb336e7631'
(
    update_time DateTime DEFAULT now(),
    id String,
    created DateTime,
    karma Int32,
    about String,
    submitted Array(UInt32),
    submitted_count UInt32 DEFAULT length(submitted)
)
ENGINE = ReplacingMergeTree(update_time)
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
