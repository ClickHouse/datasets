-- The biggest open pull requests by changed lines of code, with their test lines next to them.
-- Pull requests into master, not the robots' release and backport ones; documentation, CI and
-- contrib are not counted, and drafts are marked.
SELECT
    number,
    sumIf(lines_added + lines_deleted, kind = 'code') AS code_lines,
    sumIf(lines_added + lines_deleted, kind = 'test') AS test_lines,
    countIf(kind = 'code') AS code_files,
    any(i.is_draft) AS draft,
    any(i.created_at) AS created,
    any(i.author) AS author,
    any(i.title) AS title
FROM clickhouse_pr_file_changes AS d
INNER JOIN
(
    SELECT number, is_draft, created_at, author, title, head_sha FROM clickhouse_github_issues FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state = 'OPEN'
      AND base_ref = 'master' AND NOT startsWith(author, 'robot-')
) AS i ON i.number = d.number AND i.head_sha = d.head_sha
GROUP BY number
ORDER BY code_lines DESC
LIMIT 1000;
