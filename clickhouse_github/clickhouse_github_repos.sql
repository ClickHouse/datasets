-- The public repositories of the ClickHouse organization: description, topics, licence,
-- language, stars, forks, archived. One row per repository; read with FINAL.
ATTACH TABLE datasets.clickhouse_github_repos UUID '256fa57a-9ed1-560c-ac15-9738c0279458'
(
    id String,
    repo LowCardinality(String),
    description String,
    created_at DateTime64(3, 'UTC'),
    updated_at DateTime64(3, 'UTC'),
    pushed_at Nullable(DateTime64(3, 'UTC')),
    is_archived Bool,
    is_fork Bool,
    stars UInt32,
    forks UInt32,
    watchers UInt32,
    default_branch String,
    homepage String,
    license LowCardinality(String),
    primary_language LowCardinality(String),
    topics Array(LowCardinality(String)),
    data JSON,
    observed_at DateTime64(3, 'UTC') COMMENT 'when the crawler read it; the version that wins in FINAL'
)
ENGINE = ReplacingMergeTree(observed_at)
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
