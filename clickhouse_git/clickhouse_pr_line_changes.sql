-- Every changed line of every pull request of the ClickHouse repository - open, merged and closed -
-- in the diff GitHub shows (see clickhouse_pr_file_changes: the same diff, the same rows per pull
-- request, kept up to date every minute). The columns are those of clickhouse_line_changes without
-- the blame ones (prev_*), which exist only for a linear history.
--
-- A hunk is a run of consecutive changed lines, as `git diff -U0` makes them; the line counts are
-- taken from the diff with context, so that they add up to clickhouse_pr_file_changes and GitHub.
-- `line` is the text without its indentation; `indent` counts a tab as 4; `line_type` is
-- clickhouse-git-import's rough guess for C++.
ATTACH TABLE datasets.clickhouse_pr_line_changes UUID '35ad2260-f7f2-5c26-affb-8278f6dc4776'
(
    number UInt32 COMMENT 'pull request number',
    head_sha String,
    merge_commit String,
    base_ref LowCardinality(String),
    file_change_type Enum8('Add' = 1, 'Delete' = 2, 'Modify' = 3, 'Rename' = 4, 'Copy' = 5, 'Type' = 6),
    path LowCardinality(String),
    old_path LowCardinality(String),
    sign Int8,
    line_number_old UInt32,
    line_number_new UInt32,
    hunk_num UInt32,
    hunk_start_line_number_old UInt32,
    hunk_start_line_number_new UInt32,
    hunk_lines_added UInt32,
    hunk_lines_deleted UInt32,
    hunk_context LowCardinality(String),
    line String,
    indent UInt8,
    line_type Enum8('Empty' = 0, 'Comment' = 1, 'Punct' = 2, 'Code' = 3),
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
ORDER BY (number, path, hunk_num, sign, line_number_old, line_number_new)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
