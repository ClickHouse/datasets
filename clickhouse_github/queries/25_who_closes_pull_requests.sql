-- Who closes the most pull requests without merging them. In ClickHouse/ClickHouse, per person: pull
-- requests they closed, split into their own (given up or superseded) and other people's (declined),
-- and when they did it first and last.
--
-- The closer is the actor of the last `closed` event of a pull request that stayed closed. Backports
-- and cherry picks, which the CI opens and closes itself, are left out, and so are bots and AI agents
-- writing from ordinary user accounts (`groeneai` and the like).
SELECT
    closer,
    count() AS closed,
    countIf(closer = author) AS own,
    countIf(closer != author) AS of_others,
    min(closed_at) AS first,
    max(closed_at) AS last
FROM
(
    SELECT e.number, argMax(e.actor, e.time) AS closer, max(e.time) AS closed_at, any(i.author) AS author
    FROM clickhouse_github_events AS e FINAL
    INNER JOIN
    (
        SELECT number, author FROM clickhouse_github_issues FINAL
        WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state = 'CLOSED'
            AND NOT match(title, '^(Backport|Cherry pick)')
    ) AS i USING (number)
    WHERE e.repo = 'ClickHouse/ClickHouse' AND e.type = 'closed'
    GROUP BY e.number
)
WHERE closer NOT IN (SELECT login FROM clickhouse_github_users WHERE type = 'Bot')
    AND NOT startsWith(closer, 'robot-')
    AND closer NOT IN ('groeneai', 'snelheidai', 'oranjeai', 'clickgapai', 'polyglotAI-bot', 'nerveai',
                       'neuroalexey', 'loomsai', 'connectorsec', 'codecov-commenter', 'golangcibot')
GROUP BY closer
ORDER BY closed DESC
LIMIT 1000;
