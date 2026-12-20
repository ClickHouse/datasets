-- What people say when they close a pull request. In ClickHouse/ClickHouse, the newest first: pull
-- requests closed without merging, with the comment the closer wrote just before - within the hour
-- before the close, as the "Close with comment" button does in seconds.
--
-- Bots, which close stale pull requests with a form letter, AI agents writing from ordinary user
-- accounts (`groeneai` and the like), and the CI's cherry-pick pull requests are left out.
WITH
closes AS
(
    SELECT e.number, argMax(e.actor, e.time) AS closer, max(e.time) AS closed_at,
           any(i.title) AS title, any(i.author) AS author
    FROM clickhouse_github_events AS e FINAL
    INNER JOIN
    (
        SELECT number, title, author FROM clickhouse_github_issues FINAL
        WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state = 'CLOSED'
            AND NOT startsWith(title, 'Cherry pick')
    ) AS i USING (number)
    WHERE e.repo = 'ClickHouse/ClickHouse' AND e.type = 'closed'
    GROUP BY e.number
),
comments AS
(
    SELECT number, author, created_at, body
    FROM clickhouse_github_comments FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND deleted = 0 AND body != ''
        AND type IN ('IssueComment', 'PullRequestReview')
)
SELECT
    q.closed_at,
    q.number,
    q.title,
    q.author,
    q.closer,
    dateDiff('second', c.created_at, q.closed_at) AS seconds_before,
    c.body AS comment
FROM closes AS q
ASOF INNER JOIN comments AS c
    ON c.number = q.number AND c.author = q.closer AND c.created_at <= q.closed_at + INTERVAL 1 MINUTE
WHERE c.created_at >= q.closed_at - INTERVAL 1 HOUR
    AND q.closer NOT IN (SELECT login FROM clickhouse_github_users WHERE type = 'Bot')
    AND NOT startsWith(q.closer, 'robot-')
    AND q.closer NOT IN ('groeneai', 'snelheidai', 'oranjeai', 'clickgapai', 'polyglotAI-bot', 'nerveai',
                         'neuroalexey', 'loomsai', 'connectorsec', 'codecov-commenter', 'golangcibot')
ORDER BY q.closed_at DESC
LIMIT 1000;
