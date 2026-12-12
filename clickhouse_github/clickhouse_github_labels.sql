-- Labels of each repository with their colours and descriptions, to draw them as GitHub does.
ATTACH TABLE datasets.clickhouse_github_labels UUID '877514fe-8174-5418-8d5c-66149c71ce7b'
(
    repo LowCardinality(String),
    id String,
    name String,
    color FixedString(6),
    description String,
    is_default Bool,
    created_at Nullable(DateTime64(3, 'UTC')),
    updated_at Nullable(DateTime64(3, 'UTC')),
    observed_at DateTime64(3, 'UTC') COMMENT 'when the crawler read it; the version that wins in FINAL'
)
ENGINE = ReplacingMergeTree(observed_at)
ORDER BY (repo, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
