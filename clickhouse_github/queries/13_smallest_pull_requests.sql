-- The smallest merged pull requests. In ClickHouse/ClickHouse, by lines added plus deleted, and among
-- pull requests of the same size the most discussed first.
--
-- Pull requests that change no lines at all (a renamed or binary file only) are left out.
SELECT
    additions + deletions AS lines,
    additions,
    deletions,
    changed_files,
    comments,
    number,
    author,
    title,
    merged_at
FROM clickhouse_github_issues FINAL
WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state = 'MERGED' AND lines > 0
ORDER BY lines, comments DESC, number DESC
LIMIT 1000;
