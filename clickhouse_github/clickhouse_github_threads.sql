-- The crawler's ledger: one row per complete or incomplete read of an issue, pull request or
-- discussion, with the ids of every comment and reaction it found. Reconciliation compares the
-- newest complete read against clickhouse_github_comments / _reactions to find what was
-- deleted; the monitor uses it to check that every issue has been read.
ATTACH TABLE datasets.clickhouse_github_threads UUID '0456a81d-4e4f-5975-963c-206b2ac0a3c4'
(
    repo LowCardinality(String),
    number UInt32,
    type LowCardinality(String),
    id String,
    started_at DateTime64(3, 'UTC'),
    complete Bool,
    comment_ids Array(String),
    reaction_ids Array(String),
    observed_at DateTime64(3, 'UTC') COMMENT 'when the crawler read it; the version that wins in FINAL'
)
ENGINE = ReplacingMergeTree
ORDER BY (repo, number, observed_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
