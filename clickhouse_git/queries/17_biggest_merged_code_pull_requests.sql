-- The biggest merged pull requests by changed lines of code, with their test lines next to them.
-- Pull requests into master, so a change and its backports count once, and not the robots' release
-- ones; documentation, CI and contrib are not counted.
SELECT
    number,
    sumIf(lines_added + lines_deleted, kind = 'code') AS code_lines,
    sumIf(lines_added + lines_deleted, kind = 'test') AS test_lines,
    countIf(kind = 'code') AS code_files,
    any(i.merged_at) AS merged,
    any(i.author) AS author,
    any(i.title) AS title
FROM clickhouse_pr_file_changes AS d
INNER JOIN
(
    SELECT number, merged_at, author, title FROM clickhouse_github_issues FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state = 'MERGED' AND base_ref = 'master'
      AND NOT startsWith(author, 'robot-')
) AS i ON i.number = d.number
GROUP BY number
ORDER BY code_lines DESC
LIMIT 1000;
