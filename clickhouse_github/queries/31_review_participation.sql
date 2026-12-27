-- How evenly is code review shared in the team? The participation ratio (the inverse Simpson index) of
-- the reviewers of ClickHouse/ClickHouse, by month: the number of people who, reviewing equally much,
-- would give the same concentration.
--
-- It is 1 / sum(p²), where p is a person's share of the month's reviews. It equals the number of
-- reviewers if all of them review the same number of pull requests, and 1 if one person does
-- everything. A pull request counts once per reviewer and month, and only if it is someone else's.
-- Bots and AI agents are left out.
SELECT
    month,
    round(pow(sum(pull_requests), 2) / sum(pow(pull_requests, 2)), 2) AS participation_ratio
FROM
(
    SELECT
        toStartOfMonth(e.time) AS month,
        e.actor AS reviewer,
        uniqExact(e.number) AS pull_requests
    FROM clickhouse_github_events AS e FINAL
    INNER JOIN
    (
        SELECT number, author FROM clickhouse_github_issues FINAL
        WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest'
    ) AS i USING (number)
    WHERE e.repo = 'ClickHouse/ClickHouse' AND e.type IN ('reviewed', 'review_commented')
        AND e.actor NOT IN ('', i.author)
        AND e.actor NOT IN (SELECT login FROM clickhouse_github_users WHERE type = 'Bot')
        AND NOT startsWith(e.actor, 'robot-')
        AND e.actor NOT IN ('groeneai', 'snelheidai', 'oranjeai', 'clickgapai', 'polyglotAI-bot', 'nerveai',
                            'neuroalexey', 'loomsai', 'connectorsec', 'codecov-commenter', 'golangcibot')
    GROUP BY month, reviewer
)
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'participation_ratio';
