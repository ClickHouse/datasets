-- Every comment of the public ClickHouse repositories as it is now: issue and pull request
-- comments, reviews (with their state: APPROVED, CHANGES_REQUESTED, COMMENTED, DISMISSED), review
-- comments on lines of code with their diff hunk, discussion comments and replies, and commit
-- comments (number 0). One row per comment id; read with FINAL.
--
-- `deleted` = 1: the comment is gone - a complete re-read of its thread no longer had it, or a
-- webhook reported its deletion. The text as it was is in clickhouse_github_events.
-- A review comment's parent_id is its review; a discussion reply's parent_id is the comment it
-- replies to. Review comments are grouped into conversations by clickhouse_github_review_threads.
ATTACH TABLE datasets.clickhouse_github_comments UUID 'b163db10-fc02-5e50-b6cc-ba0e3e607215'
(
    repo LowCardinality(String),
    number UInt32,
    id String,
    type Enum8('IssueComment' = 1, 'PullRequestReview' = 2, 'PullRequestReviewComment' = 3, 'DiscussionComment' = 4, 'CommitComment' = 5),
    parent_id String,
    reply_to String,
    author LowCardinality(String),
    author_id String,
    author_association LowCardinality(String),
    created_at DateTime64(3, 'UTC'),
    updated_at DateTime64(3, 'UTC'),
    published_at Nullable(DateTime64(3, 'UTC')) COMMENT 'reviews: when submitted',
    last_edited_at Nullable(DateTime64(3, 'UTC')),
    body String CODEC(ZSTD(3)),
    state LowCardinality(String) COMMENT 'reviews',
    path String,
    line Nullable(UInt32),
    original_line Nullable(UInt32),
    start_line Nullable(UInt32),
    diff_hunk String CODEC(ZSTD(3)),
    commit_id String,
    original_commit_id String,
    outdated Bool,
    is_minimized Bool,
    minimized_reason LowCardinality(String),
    is_answer Bool,
    upvotes UInt32,
    reactions Map(LowCardinality(String), UInt32),
    deleted UInt8,
    data JSON,
    observed_at DateTime64(3, 'UTC') COMMENT 'when the crawler read it; the version that wins in FINAL'
)
ENGINE = ReplacingMergeTree(observed_at)
ORDER BY (repo, number, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
