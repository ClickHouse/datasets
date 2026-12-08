-- Milestones of each repository.
ATTACH TABLE datasets.clickhouse_github_milestones UUID 'd3eefc6d-c0e9-5fdf-a904-c07c84aa0b9b'
(
    repo LowCardinality(String),
    id String,
    number UInt32,
    title String,
    description String,
    state LowCardinality(String),
    due_on Nullable(DateTime64(3, 'UTC')),
    creator LowCardinality(String),
    created_at Nullable(DateTime64(3, 'UTC')),
    updated_at Nullable(DateTime64(3, 'UTC')),
    closed_at Nullable(DateTime64(3, 'UTC')),
    observed_at DateTime64(3, 'UTC') COMMENT 'when the crawler read it; the version that wins in FINAL'
)
ENGINE = ReplacingMergeTree(observed_at)
ORDER BY (repo, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
