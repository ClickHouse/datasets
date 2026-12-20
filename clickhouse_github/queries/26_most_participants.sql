-- Pull requests with the most people taking part. Across the organization: how many different people
-- other than the author commented, reviewed or commented on a line, with the people themselves.
--
-- Bots and AI agents writing from ordinary user accounts (`groeneai` and the like) are not counted.
SELECT
    e.repo,
    e.number,
    uniqExact(e.actor) AS people,
    countIf(e.type = 'commented') AS comments,
    countIf(e.type = 'reviewed') AS reviews,
    countIf(e.type = 'review_commented') AS line_comments,
    any(i.title) AS title,
    any(i.author) AS author,
    any(i.state) AS state,
    any(i.created_at) AS created_at,
    groupUniqArray(e.actor) AS participants
FROM clickhouse_github_events AS e FINAL
INNER JOIN
(
    SELECT repo, number, title, author, state, created_at FROM clickhouse_github_issues FINAL
    WHERE type = 'PullRequest'
) AS i USING (repo, number)
WHERE e.type IN ('commented', 'reviewed', 'review_commented')
    AND e.actor != i.author AND e.actor != ''
    AND e.actor NOT IN (SELECT login FROM clickhouse_github_users WHERE type = 'Bot')
    AND NOT startsWith(e.actor, 'robot-')
    AND e.actor NOT IN ('groeneai', 'snelheidai', 'oranjeai', 'clickgapai', 'polyglotAI-bot', 'nerveai',
                        'neuroalexey', 'loomsai', 'connectorsec', 'codecov-commenter', 'golangcibot',
                        'CLAassistant')
GROUP BY e.repo, e.number
ORDER BY people DESC, comments + reviews + line_comments DESC
LIMIT 1000;
