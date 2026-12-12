-- Issues, pull requests and discussions of the public ClickHouse repositories as they are now:
-- one row per (repo, number), with title, body, state, labels, assignees, milestone, and for pull
-- requests branches, merge and diff size. Read with FINAL. Together with clickhouse_github_comments,
-- clickhouse_github_review_threads and clickhouse_github_events this is what GitHub shows on an
-- issue or pull request page; see queries/.
--
-- `deleted` = 1 marks an issue GitHub reports deleted (webhook issues.deleted). The previous
-- versions of title and body are in clickhouse_github_events (renamed_title, edited).
ATTACH TABLE datasets.clickhouse_github_issues UUID '379d2536-042d-5dfd-a05c-b58731eab5e0'
(
    repo LowCardinality(String),
    number UInt32,
    type Enum8('Issue' = 1, 'PullRequest' = 2, 'Discussion' = 3),
    id String,
    title String,
    body String CODEC(ZSTD(3)),
    state LowCardinality(String) COMMENT 'OPEN, CLOSED, MERGED',
    state_reason LowCardinality(String) COMMENT 'COMPLETED, NOT_PLANNED, DUPLICATE, REOPENED',
    author LowCardinality(String),
    author_id String,
    author_association LowCardinality(String),
    created_at DateTime64(3, 'UTC'),
    updated_at DateTime64(3, 'UTC'),
    closed_at Nullable(DateTime64(3, 'UTC')),
    last_edited_at Nullable(DateTime64(3, 'UTC')),
    merged_at Nullable(DateTime64(3, 'UTC')),
    merged_by LowCardinality(String),
    is_draft Bool,
    locked Bool,
    labels Array(LowCardinality(String)),
    assignees Array(LowCardinality(String)),
    milestone LowCardinality(String),
    comments UInt32,
    reactions Map(LowCardinality(String), UInt32),
    base_ref String,
    head_ref String,
    head_repo LowCardinality(String),
    head_sha String,
    merge_commit String,
    additions UInt32,
    deletions UInt32,
    changed_files UInt32,
    category LowCardinality(String) COMMENT 'discussions',
    answer_id String COMMENT 'discussions: the comment marked as the answer',
    issue_type LowCardinality(String),
    parent String COMMENT 'parent issue (owner/repo#n) of a sub-issue',
    deleted UInt8,
    data JSON,
    observed_at DateTime64(3, 'UTC') COMMENT 'when the crawler read it; the version that wins in FINAL'
)
ENGINE = ReplacingMergeTree(observed_at)
ORDER BY (repo, number)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
