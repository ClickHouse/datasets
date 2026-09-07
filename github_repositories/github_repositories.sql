-- Snapshots of popular GitHub repositories: the default branch archive of each repository is stored in the
-- bucket (raw/github_repositories/zip/<owner>@<repo>.zip) and this table records what was fetched.
ATTACH TABLE datasets.github_repositories UUID 'c2046433-6094-5ff2-b062-eb8643401e9b'
(
    fetched_at DateTime,
    repo String,
    default_branch String,
    status Enum8('ok' = 1, 'no_branch' = 2, 'empty' = 3, 'corrupt' = 4, 'too_large' = 5),
    zip_size UInt64,
    files UInt32,
    total_size UInt64
)
ENGINE = ReplacingMergeTree(fetched_at)
ORDER BY repo
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 86400;
