-- Every commit of every pull request of the ClickHouse repository - open, merged and closed - from
-- the merge base of the diff GitHub shows to the head (see clickhouse_pr_file_changes), with the
-- statistics clickhouse_commits has. Merge commits are left out, as in clickhouse_commits: merging
-- master into a pull request is not a change of its own. `message` is the first line, `author` the
-- name after .mailmap, `time` the committer time, again as in clickhouse_commits. A commit that
-- later reached master is in both tables. Kept up to date every minute (clickhouse_git/prs); a
-- force push replaces the commits of a pull request with the new ones.
ATTACH TABLE datasets.clickhouse_pr_commits UUID '81c03d4e-368d-5632-ba47-5afe68f372fc'
(
    number UInt32 COMMENT 'pull request number',
    head_sha String,
    merge_commit String,
    base_ref LowCardinality(String),
    hash String,
    author LowCardinality(String),
    time DateTime,
    message String,
    files_added UInt32,
    files_deleted UInt32,
    files_renamed UInt32,
    files_modified UInt32,
    lines_added UInt32,
    lines_deleted UInt32,
    hunks_added UInt32,
    hunks_removed UInt32,
    hunks_changed UInt32
)
ENGINE = MergeTree
PARTITION BY intDiv(number, 1000)
ORDER BY (number, time, hash)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
