-- Everything that happened in the public repositories of the ClickHouse organization on GitHub,
-- one row per event, immutable: issues and pull requests opened, every comment, review, review
-- comment and commit comment as first written, every later revision of every text with the text
-- before and after, labels added and removed, assignments, review requests, approvals and
-- dismissals, merges, closes, renames, cross-references, force pushes, commits, reactions,
-- releases, forks - and, from webhooks, what the API cannot show afterwards: deleted comments
-- with their text, unstarring, pushes, branch creation and deletion, CI runs.
--
-- `source` says where a row came from. 'api' rows are read from the GraphQL API and carry
-- GitHub's own node id as event_id: the timeline item, the edit, the reaction, the comment. A
-- thread read again produces the same rows, which collapse. 'webhook' rows are deliveries the API
-- has no record of, with the delivery GUID as event_id and `type` spelled event.action
-- (issue_comment.deleted). Deliveries that duplicate an API event are kept only in
-- clickhouse_github_webhooks. 'reconcile' rows are found by comparison: a comment or reaction
-- that a complete re-read of its thread no longer shows was deleted between the two reads.
--
-- `type` for API rows is the timeline item type in snake case without "Event" (labeled,
-- unlabeled, review_requested, review_dismissed, renamed_title, head_ref_force_pushed,
-- added_to_merge_queue, ...), plus: opened (an issue, PR or discussion; body is the text as
-- first written), commented, reviewed, review_commented, commit_commented, edited (body is the
-- new text, previous_body the one before), reacted, committed, released, forked, starred,
-- answered. `data` has the whole item as GitHub returned it, for the fields that have no column.
ATTACH TABLE datasets.clickhouse_github_events UUID '950ec12f-76bd-5dcb-87d3-6d8e50345865'
(
    event_id String COMMENT 'GitHub node id of the item, edit or reaction; the delivery GUID for webhooks',
    time DateTime64(3, 'UTC'),
    type LowCardinality(String),
    source Enum8('api' = 1, 'webhook' = 2, 'reconcile' = 3),
    repo LowCardinality(String) COMMENT 'owner/name',
    number UInt32 COMMENT 'issue, pull request or discussion number; 0 for repository-level events',
    subject_type LowCardinality(String) COMMENT 'what the event is about: Issue, PullRequest, IssueComment, ...',
    subject_id String COMMENT 'its node id: joins clickhouse_github_issues.id / clickhouse_github_comments.id',
    actor LowCardinality(String) COMMENT 'login; for commits the author',
    actor_id String COMMENT 'node id: joins clickhouse_github_users.id',
    label String,
    target String COMMENT 'assignee, requested reviewer, enqueuer, blocked user',
    title String COMMENT 'new title (renamed_title), the issue title (opened)',
    previous_title String,
    body String CODEC(ZSTD(3)) COMMENT 'the text written: comment, review, revision, dismissal message, commit message',
    previous_body String CODEC(ZSTD(3)) COMMENT 'for edited: the revision before',
    commit_id String,
    state LowCardinality(String) COMMENT 'review state, close reason, lock reason, check conclusion',
    reaction LowCardinality(String),
    ref String COMMENT 'a referenced issue (owner/repo#n), branch or tag',
    data JSON,
    observed_at DateTime64(3, 'UTC') COMMENT 'when the crawler read it; the version that wins in FINAL'
)
ENGINE = ReplacingMergeTree(observed_at)
PARTITION BY toYear(time)
ORDER BY (repo, number, time, event_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
