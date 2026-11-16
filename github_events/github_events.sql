-- All public events on GitHub since 2011, flattened into one wide table (7+ billion rows).
--
-- An archive for the past and a collector for the present, because the archive stopped being
-- complete. [GH Archive](https://www.gharchive.org/) has been losing events since about the
-- start of 2026 (igrigorik/gharchive.org#310, #312, #320, #323) and the loss is severe - for
-- 2026-10-21 hour 0 its file holds 11.5 MB where a full capture of that hour runs to hundreds.
-- It is still the only public record of history, so it stays; for anything current this dataset
-- polls GitHub's own firehose:
--
--     gharchive   hourly .json.gz from data.gharchive.org, 2011-02 onwards   -> history
--     firehose    api.github.com/events, polled continuously                 -> now
--
-- `source` says which one a row came from. They are deduplicated on the event `id`, and in one
-- direction only: an archive file loaded after the fact never overwrites what the collector
-- already captured. So for any hour the collector was running,
--
--     countIf(source = 'gharchive')  is what the FIREHOSE missed, and
--     countIf(source = 'firehose')   includes everything GH ARCHIVE missed.
--
-- 'none' appears on the marker row written for an hour GH Archive never published at all.
--
-- The per-hour archive ledger is [github_events_hours](../github_events/); the collector's own
-- minute-by-minute health, including whether it is keeping up, is in
-- [github_events_firehose](../github_events/).
--
-- GitHub shrank the payloads in October 2025 and some columns died with it. Per GitHub's
-- changelog of 2025-08-08, PushEvent no longer carries its commit list or counts, and
-- PullRequestEvent lost most of its fields - the field count went from over 400 to about 60, and
-- `payload.pull_request.body` went with it. So `push_size`, `push_distinct_size`, `commits`,
-- `additions`, `deletions`, `changed_files` and much of `body` are populated for older rows and
-- empty for recent ones. That is the source changing, not the loader losing them.
--
-- `id` IS THE EVENT ID AND IT IS 0 FOR 2012 THROUGH 2014. GH Archive's old format (the one with
-- `actor_attributes` and `repository` instead of `actor` and `repo`) carries no event id at all;
-- February 2011 has one and so does everything from 2015. Deduplication is therefore only
-- possible from 2015 on, which is no loss - the collector only ever sees today.
--
-- The IDS are here so that things can be joined, and because a login is not an identity: users
-- are renamed, repositories are transferred, and the only stable handle GitHub gives is the
-- numeric id. Every entity this table flattens now carries its own - actor, repo, org, issue,
-- pull request, review, release, comment, label, milestone, fork, and the users behind them.
--
-- The enum columns fall back instead of failing. GitHub adds verbs: this hour alone carries
-- action = 'updated' and 'dismissed', neither of which the original enum had, and an hourly cron
-- that dies whenever a new one appears is worse than one that records it as the fallback member.
-- The loader maps anything outside the enum to 'none' (or 'Event', 'unknown', 'NONE'), and the
-- dataset's monitor counts those rows so a new verb shows up as a number rather than as silence.
--
-- Two families of ID are deliberately not here. `gravatar_id` is an empty string on every event
-- in the modern format, and `node_id` is a base64 re-encoding of the type and the numeric id that
-- only the GraphQL API needs - both would cost billions of rows to carry nothing new.
ATTACH TABLE datasets.github_events UUID '15db59ac-8101-50a0-9a8a-bf4109823e7b'
(
    -- The GitHub event id, unique across all of GitHub. 0 before 2015; see above. This is the
    -- key the two archives are merged on.
    id UInt64,
    -- Which source this row came from: 'gharchive', 'firehose', or 'none' for the marker row
    -- of an hour GH Archive never published.
    source LowCardinality(String),
    file_time DateTime,
    event_type Enum8('CommitCommentEvent' = 1, 'CreateEvent' = 2, 'DeleteEvent' = 3, 'ForkEvent' = 4, 'GollumEvent' = 5, 'IssueCommentEvent' = 6, 'IssuesEvent' = 7, 'MemberEvent' = 8, 'PublicEvent' = 9, 'PullRequestEvent' = 10, 'PullRequestReviewCommentEvent' = 11, 'PushEvent' = 12, 'ReleaseEvent' = 13, 'SponsorshipEvent' = 14, 'WatchEvent' = 15, 'GistEvent' = 16, 'FollowEvent' = 17, 'DownloadEvent' = 18, 'PullRequestReviewEvent' = 19, 'ForkApplyEvent' = 20, 'Event' = 21, 'TeamAddEvent' = 22),
    actor_login LowCardinality(String),
    actor_id UInt64,
    repo_name LowCardinality(String),
    repo_id UInt64,
    -- The organisation the repository belongs to, where there is one (about a fifth of events).
    -- The login is carried too, because an org id with no name is not usable.
    org_login LowCardinality(String),
    org_id UInt64,
    created_at DateTime,
    updated_at DateTime,
    action Enum8('none' = 0, 'created' = 1, 'added' = 2, 'edited' = 3, 'deleted' = 4, 'opened' = 5, 'closed' = 6, 'reopened' = 7, 'assigned' = 8, 'unassigned' = 9, 'labeled' = 10, 'unlabeled' = 11, 'review_requested' = 12, 'review_request_removed' = 13, 'synchronize' = 14, 'started' = 15, 'published' = 16, 'update' = 17, 'create' = 18, 'fork' = 19, 'merged' = 20, 'forked' = 21, 'updated' = 22, 'dismissed' = 23, 'resolved' = 24, 'unresolved' = 25, 'pinned' = 26, 'unpinned' = 27, 'locked' = 28, 'unlocked' = 29, 'transferred' = 30, 'milestoned' = 31, 'demilestoned' = 32, 'converted_to_draft' = 33, 'ready_for_review' = 34, 'auto_merge_enabled' = 35, 'auto_merge_disabled' = 36, 'enqueued' = 37, 'dequeued' = 38, 'typed' = 39, 'untyped' = 40, 'prereleased' = 41, 'released' = 42, 'deleted_branch' = 43, 'renamed' = 44, 'converted' = 45, 'reviewed' = 46),
    comment_id UInt64,
    -- For a pull request review comment: the review it belongs to, and the comment it replies to.
    comment_in_reply_to_id UInt64,
    comment_review_id UInt64,
    body String,
    path String,
    position Int32,
    line Int32,
    ref LowCardinality(String),
    ref_type Enum8('none' = 0, 'branch' = 1, 'tag' = 2, 'repository' = 3, 'unknown' = 4),
    creator_user_login LowCardinality(String),
    creator_user_id UInt64,
    -- The issue or pull request this event is about. Both ids are present on a pull request
    -- event, because GitHub models a PR as an issue as well, and they are different numbers.
    issue_id UInt64,
    pull_request_id UInt64,
    number UInt32,
    title String,
    labels Array(LowCardinality(String)),
    label_ids Array(UInt64),
    milestone_id UInt64,
    state Enum8('none' = 0, 'open' = 1, 'closed' = 2),
    locked UInt8,
    assignee LowCardinality(String),
    assignee_id UInt64,
    assignees Array(LowCardinality(String)),
    assignee_ids Array(UInt64),
    comments UInt32,
    author_association Enum8('NONE' = 0, 'CONTRIBUTOR' = 1, 'OWNER' = 2, 'COLLABORATOR' = 3, 'MEMBER' = 4, 'MANNEQUIN' = 5, 'FIRST_TIME_CONTRIBUTOR' = 6, 'FIRST_TIMER' = 7),
    closed_at DateTime,
    merged_at DateTime,
    merge_commit_sha String,
    requested_reviewers Array(LowCardinality(String)),
    requested_reviewer_ids Array(UInt64),
    requested_teams Array(LowCardinality(String)),
    requested_team_ids Array(UInt64),
    head_ref LowCardinality(String),
    head_sha String,
    -- The fork a pull request comes from and the repository it targets. head_repo_id differs
    -- from repo_id exactly when the PR was opened from a fork.
    head_repo_id UInt64,
    base_ref LowCardinality(String),
    base_sha String,
    base_repo_id UInt64,
    merged UInt8,
    mergeable UInt8,
    rebaseable UInt8,
    mergeable_state Enum8('unknown' = 0, 'dirty' = 1, 'clean' = 2, 'unstable' = 3, 'draft' = 4, 'blocked' = 5, 'behind' = 6, 'has_hooks' = 7),
    merged_by LowCardinality(String),
    merged_by_id UInt64,
    review_comments UInt32,
    maintainer_can_modify UInt8,
    commits UInt32,
    additions UInt32,
    deletions UInt32,
    changed_files UInt32,
    diff_hunk String,
    original_position UInt32,
    commit_id String,
    original_commit_id String,
    push_size UInt32,
    push_distinct_size UInt32,
    -- PushEvent carries its own id, and repeats the repository id in the payload.
    push_id UInt64,
    member_login LowCardinality(String),
    member_id UInt64,
    release_tag_name String,
    release_name String,
    release_id UInt64,
    release_author_id UInt64,
    review_state Enum8('none' = 0, 'approved' = 1, 'changes_requested' = 2, 'commented' = 3, 'dismissed' = 4, 'pending' = 5),
    review_id UInt64,
    -- The repository created by a ForkEvent, which is a different repository from repo_id.
    forkee_id UInt64,
    -- Event ids are scattered through a key sorted by event type and repository, so a minmax
    -- index would prune nothing. A bloom filter makes "what was event 17762992957" answerable
    -- without reading seven billion rows.
    INDEX idx_id id TYPE bloom_filter GRANULARITY 4,
    -- The sort key starts with event type and repository, so "everything in this hour" would
    -- otherwise be a full scan - and the archive loader asks exactly that, once an hour, to find
    -- which events the collector already has. Rows arrive in time order, so a minmax index on
    -- file_time is almost perfectly selective and costs a few bytes a granule.
    INDEX idx_file_time file_time TYPE minmax GRANULARITY 1,
    PROJECTION max_file_time
    (
        SELECT max(file_time)
    ),

    -- Full-text search over `body` and `title`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(body, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX body_text(body) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(body)) GRANULARITY 1,
    INDEX title_text(title) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(title)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (event_type, repo_name, created_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
