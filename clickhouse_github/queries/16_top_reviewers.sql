-- Top reviewers by pull requests and by the size of the code reviewed. In ClickHouse/ClickHouse:
-- pull requests of others they reviewed or commented on line by line, the lines changed in them, and
-- the sum of the square roots of those sizes, which counts a large pull request for more than a small
-- one but not proportionally.
--
-- The ranking is by the square-root sum; `kind` tells people from bots.
SELECT
    r.reviewer,
    any(u.type) AS kind,
    count() AS pull_requests,
    sum(i.lines) AS lines,
    round(sum(sqrt(i.lines))) AS sqrt_lines,
    round(median(i.lines)) AS median_lines
FROM
(
    SELECT DISTINCT number, actor AS reviewer
    FROM clickhouse_github_events
    WHERE repo = 'ClickHouse/ClickHouse' AND type IN ('reviewed', 'review_commented')
) AS r
INNER JOIN
(
    SELECT number, author, additions + deletions AS lines FROM clickhouse_github_issues FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest'
) AS i USING (number)
LEFT JOIN
(
    SELECT login, type FROM clickhouse_github_users FINAL
) AS u ON u.login = r.reviewer
WHERE r.reviewer != i.author
GROUP BY r.reviewer
ORDER BY sqrt_lines DESC
LIMIT 1000;
