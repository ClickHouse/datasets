-- One row per crawler run: requests, GraphQL cost, failures, rows written per table.
ATTACH TABLE datasets.clickhouse_github_crawls UUID 'ca976397-f9b9-527c-878e-6b2c8e8420d6'
(
    started_at DateTime64(3, 'UTC'),
    finished_at DateTime64(3, 'UTC'),
    kind LowCardinality(String),
    pid UInt32,
    requests UInt32,
    cost UInt32,
    failures UInt32,
    rate_remaining UInt32,
    credential LowCardinality(String) COMMENT 'app or token',
    rows Map(LowCardinality(String), UInt64)
)
ENGINE = ReplacingMergeTree
ORDER BY (started_at, pid)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
