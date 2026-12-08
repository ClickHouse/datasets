-- Releases of the public ClickHouse repositories, with notes, assets (in data.releaseAssets:
-- name, size, download count) and reactions. One row per release; read with FINAL.
ATTACH TABLE datasets.clickhouse_github_releases UUID '6a9f3e5a-4836-5670-88b3-3526713f7cb4'
(
    repo LowCardinality(String),
    id String,
    tag_name String,
    name String,
    description String CODEC(ZSTD(3)),
    author LowCardinality(String),
    created_at DateTime64(3, 'UTC'),
    published_at Nullable(DateTime64(3, 'UTC')),
    updated_at Nullable(DateTime64(3, 'UTC')),
    is_draft Bool,
    is_prerelease Bool,
    is_latest Bool,
    tag_commit String,
    reactions Map(LowCardinality(String), UInt32),
    deleted UInt8,
    data JSON,
    observed_at DateTime64(3, 'UTC') COMMENT 'when the crawler read it; the version that wins in FINAL'
)
ENGINE = ReplacingMergeTree(observed_at)
ORDER BY (repo, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
