-- Every file changed by every pull request of the ClickHouse repository - open, merged and closed -
-- as GitHub shows it on the "Files changed" tab: the diff from the merge base of the pull request's
-- base branch and its head to its head. Computed with git from refs/pull/<number>/head, so it
-- covers pull requests that never reached master, which clickhouse_file_changes does not.
--
-- A merged pull request is compared against the first parent of its merge commit, an open or closed
-- one against the current tip of its base branch (master, or a release branch for a backport). Both
-- come from clickhouse_github_issues. Unlike clickhouse_file_changes no path is skipped: contrib/
-- and docs/ are here, told apart by `kind`.
--
-- `kind` sorts paths, first rule that matches: 'ci' - ci/, .github/, docker/, packages/, .claude/,
-- .githooks/, tests/ci/; 'test' - tests/, any directory named tests or test (src/*/tests holds the
-- gtest unit tests), a gtest_* file; 'docs' - docs/ or a .md file; 'contrib' - contrib/ (a submodule
-- bump is one line added and one deleted) and .gitmodules; 'code' - everything else.
--
-- One set of rows per pull request, for the head, merge commit and base branch that
-- clickhouse_github_issues has now; a pull request with an empty diff has no rows. Kept up to date
-- every minute (clickhouse_git/prs). Join clickhouse_github_issues on number (repo =
-- 'ClickHouse/ClickHouse') for the title, state and author. clickhouse_pr_line_changes has the
-- lines of the same diff, clickhouse_pr_commits the commits.
--
-- Partitioned by thousands of pull request numbers: a minute's changes replace only the partitions
-- of the pull requests that changed.
ATTACH TABLE datasets.clickhouse_pr_file_changes UUID 'aee78a45-e401-5b23-a0d5-3ba31ec3ec08'
(
    number UInt32 COMMENT 'pull request number',
    head_sha String COMMENT 'the head commit the diff was computed for (clickhouse_github_issues.head_sha)',
    head_time DateTime COMMENT 'committer time of the head commit',
    merge_base String COMMENT 'where the diff starts',
    merge_commit String COMMENT 'for merged pull requests; empty otherwise',
    base_ref LowCardinality(String) COMMENT 'the branch it targets',
    change_type Enum8('Add' = 1, 'Delete' = 2, 'Modify' = 3, 'Rename' = 4, 'Copy' = 5, 'Type' = 6),
    path LowCardinality(String),
    old_path LowCardinality(String) COMMENT 'for renames and copies',
    binary Bool COMMENT 'git counts no lines for a binary file',
    lines_added UInt32,
    lines_deleted UInt32,
    file_extension LowCardinality(String) DEFAULT lower(extract(path, '\\.([^./]+)$')),
    kind Enum8('code' = 1, 'test' = 2, 'docs' = 3, 'ci' = 4, 'contrib' = 5) DEFAULT multiIf(
        match(path, '^(ci|\\.github|docker|packages|\\.claude|\\.githooks|tests/ci)/'), 'ci',
        match(path, '^tests/|(^|/)tests?/|(^|/)gtest_[^/]*$'), 'test',
        match(path, '^docs/|\\.md$'), 'docs',
        match(path, '^contrib/|^\\.gitmodules$'), 'contrib',
        'code')
)
ENGINE = MergeTree
PARTITION BY intDiv(number, 1000)
ORDER BY (number, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
