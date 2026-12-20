-- What pull requests add: test, comment and code lines. For the pull requests into master opened
-- each month, merged or still open, the share of each in the lines they add. Comments and code are
-- lines of code files; test lines include the expected outputs of tests (.reference). Blank lines
-- are left out, and documentation, CI and contrib are not counted.
SELECT
    toStartOfMonth(i.created_at) AS month,
    uniqExact(number) AS pull_requests,
    countIf(kind = 'test') AS test_lines,
    countIf(kind = 'code' AND line_type = 'Comment') AS comment_lines,
    countIf(kind = 'code' AND line_type IN ('Code', 'Punct')) AS code_lines,
    round(test_lines / (test_lines + comment_lines + code_lines), 3) AS test_share,
    round(comment_lines / (test_lines + comment_lines + code_lines), 3) AS comment_share,
    round(code_lines / (test_lines + comment_lines + code_lines), 3) AS code_share
FROM clickhouse_pr_line_changes AS l
INNER JOIN
(
    SELECT number, created_at, head_sha FROM clickhouse_github_issues FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state IN ('OPEN', 'MERGED') AND base_ref = 'master'
) AS i ON i.number = l.number AND i.head_sha = l.head_sha
WHERE sign = 1 AND line_type != 'Empty' AND kind IN ('code', 'test')
GROUP BY month
ORDER BY month;
