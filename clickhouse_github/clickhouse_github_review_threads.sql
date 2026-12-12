-- Review conversations of pull requests: the file and line, whether resolved and by whom,
-- whether outdated, and the ids of the review comments in it (clickhouse_github_comments.id).
ATTACH TABLE datasets.clickhouse_github_review_threads UUID '8e65a674-d11c-52b2-b8d9-22c2a7d8f96d'
(
    repo LowCardinality(String),
    number UInt32,
    id String,
    path String,
    line Nullable(UInt32),
    start_line Nullable(UInt32),
    original_line Nullable(UInt32),
    diff_side LowCardinality(String),
    subject_type LowCardinality(String) COMMENT 'LINE or FILE',
    is_resolved Bool,
    resolved_by LowCardinality(String),
    is_outdated Bool,
    is_collapsed Bool,
    comment_ids Array(String),
    data JSON,
    observed_at DateTime64(3, 'UTC') COMMENT 'when the crawler read it; the version that wins in FINAL'
)
ENGINE = ReplacingMergeTree(observed_at)
ORDER BY (repo, number, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
