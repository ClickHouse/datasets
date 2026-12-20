-- Who asks for reviews but says nothing. In ClickHouse/ClickHouse, per person who assigned someone else
-- or requested a review on a pull request that is not theirs: on how many of those pull requests they
-- wrote nothing at all - no comment, no review, no line comment.
--
-- Bots are left out, and so are people who did this on fewer than 20 pull requests.
WITH
asked AS
(
    SELECT DISTINCT e.number, e.actor AS person
    FROM clickhouse_github_events AS e FINAL
    INNER JOIN
    (
        SELECT number, author FROM clickhouse_github_issues FINAL
        WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest'
    ) AS i USING (number)
    WHERE e.repo = 'ClickHouse/ClickHouse' AND e.type IN ('assigned', 'review_requested')
        AND e.actor != e.target AND e.actor != i.author
        AND e.actor NOT IN (SELECT login FROM clickhouse_github_users WHERE type = 'Bot')
        AND NOT startsWith(e.actor, 'robot-')
),
wrote AS
(
    SELECT DISTINCT number, actor AS person
    FROM clickhouse_github_events
    WHERE repo = 'ClickHouse/ClickHouse' AND type IN ('commented', 'reviewed', 'review_commented')
)
SELECT
    a.person,
    count() AS pull_requests,
    countIf(w.person = '') AS without_a_word,
    round(100 * without_a_word / pull_requests, 1) AS silent_pct
FROM asked AS a
LEFT JOIN wrote AS w ON w.number = a.number AND w.person = a.person
GROUP BY a.person
HAVING pull_requests >= 20
ORDER BY without_a_word DESC
LIMIT 1000;
