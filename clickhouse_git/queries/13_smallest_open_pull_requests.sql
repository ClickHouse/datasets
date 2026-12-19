-- The smallest open pull requests, with their changed lines split into code and tests. Drafts are
-- left out; documentation, CI and contrib lines are counted in the total only.
SELECT
    number,
    sumIf(lines_added + lines_deleted, kind = 'code') AS code_lines,
    sumIf(lines_added + lines_deleted, kind = 'test') AS test_lines,
    sum(lines_added + lines_deleted) AS all_lines,
    count() AS files,
    any(i.author) AS author,
    any(i.title) AS title
FROM clickhouse_pr_file_changes AS d
INNER JOIN
(
    SELECT number, author, title, head_sha FROM clickhouse_github_issues FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state = 'OPEN' AND NOT is_draft
) AS i ON i.number = d.number AND i.head_sha = d.head_sha
GROUP BY number
ORDER BY all_lines, files
LIMIT 1000;
