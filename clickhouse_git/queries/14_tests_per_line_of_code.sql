-- How much test comes with code. For the pull requests merged each month that change code, the
-- share that also change tests, and the median ratio of test lines to code lines.
SELECT
    toStartOfMonth(i.merged_at) AS month,
    count() AS pull_requests,
    round(countIf(test_lines > 0) / count(), 3) AS with_tests,
    round(median(test_lines / code_lines), 3) AS median_test_per_code_line
FROM
(
    SELECT number,
           sumIf(lines_added + lines_deleted, kind = 'code') AS code_lines,
           sumIf(lines_added + lines_deleted, kind = 'test') AS test_lines
    FROM clickhouse_pr_file_changes
    GROUP BY number
    HAVING code_lines > 0
) AS d
INNER JOIN
(
    SELECT number, merged_at FROM clickhouse_github_issues FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state = 'MERGED' AND base_ref = 'master'
) AS i ON i.number = d.number
GROUP BY month
ORDER BY month;
