-- Reactions (+1, -1, laugh, hooray, confused, heart, rocket, eyes) on issues, pull requests,
-- comments, reviews, review comments, discussions and releases, with who and when. One row per
-- reaction; read with FINAL. `removed` = 1: a complete re-read of the thread no longer had it.
-- GitHub sends no webhook for reactions, so they are only as fresh as the last read of the thread.
ATTACH TABLE datasets.clickhouse_github_reactions UUID 'ac4fdcb0-0f07-57bb-bbd7-aee4b569be98'
(
    repo LowCardinality(String),
    number UInt32,
    id String,
    subject_id String COMMENT 'joins clickhouse_github_issues.id, clickhouse_github_comments.id or clickhouse_github_releases.id',
    subject_type LowCardinality(String),
    content LowCardinality(String),
    user LowCardinality(String),
    user_id String,
    created_at DateTime64(3, 'UTC'),
    removed UInt8,
    observed_at DateTime64(3, 'UTC') COMMENT 'when the crawler read it; the version that wins in FINAL'
)
ENGINE = ReplacingMergeTree(observed_at)
ORDER BY (repo, number, subject_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
