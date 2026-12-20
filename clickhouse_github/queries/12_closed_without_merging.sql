-- Pull requests closed without merging, the most recent first. In ClickHouse/ClickHouse, with who
-- closed them.
--
-- The closer is the actor of the last `closed` event: the author giving up, a maintainer declining,
-- or a bot closing a stale pull request. The CI's own "Cherry pick #N to <release>" pull requests,
-- closed by the thousand once their backport is made, are left out.
WITH closed AS
(
    SELECT closed_at, number, title, author, created_at, comments, additions, deletions, labels
    FROM clickhouse_github_issues FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state = 'CLOSED'
        AND NOT startsWith(title, 'Cherry pick')
    ORDER BY closed_at DESC
    LIMIT 1000
)
SELECT
    c.closed_at,
    c.number,
    c.title,
    c.author,
    e.closed_by,
    c.created_at,
    c.comments,
    c.additions,
    c.deletions,
    c.labels
FROM closed AS c
LEFT JOIN
(
    SELECT number, argMax(actor, time) AS closed_by
    FROM clickhouse_github_events
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'closed' AND number IN (SELECT number FROM closed)
    GROUP BY number
) AS e USING (number)
ORDER BY c.closed_at DESC;
