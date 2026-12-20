-- Who gives up reviews: assigned to a pull request, then unassigned. In ClickHouse/ClickHouse, per person
-- assigned to pull requests of others: how often the assignment ended in an unassignment, the median time
-- until it did, and by whom - themselves, someone else, or the bot that unassigns after long inactivity.
--
-- Each assignment is paired with the next unassignment of the same person on the same pull request.
-- People with fewer than 20 assignments are left out.
WITH
assigned AS
(
    SELECT DISTINCT e.number, e.target AS person, e.time
    FROM clickhouse_github_events AS e FINAL
    INNER JOIN
    (
        SELECT number, author FROM clickhouse_github_issues FINAL
        WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest'
    ) AS i USING (number)
    WHERE e.repo = 'ClickHouse/ClickHouse' AND e.type = 'assigned' AND e.target != i.author AND e.target != ''
),
unassigned AS
(
    SELECT number, target AS person, time, actor
    FROM clickhouse_github_events FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'unassigned'
)
SELECT
    a.person,
    count() AS assignments,
    countIf(u.person != '') AS unassigned,
    round(100 * unassigned / assignments, 1) AS unassigned_pct,
    round(medianIf(dateDiff('second', a.time, u.time), u.person != '') / 86400, 1) AS median_days,
    countIf(u.person != '' AND u.actor = a.person) AS by_themselves,
    countIf(u.person != '' AND u.actor = 'clickhouse-gh') AS by_inactivity_bot,
    countIf(u.person != '' AND u.actor NOT IN (a.person, 'clickhouse-gh')) AS by_others
FROM assigned AS a
ASOF LEFT JOIN unassigned AS u ON a.number = u.number AND a.person = u.person AND u.time >= a.time
WHERE NOT startsWith(a.person, 'robot-')
GROUP BY a.person
HAVING assignments >= 20
ORDER BY unassigned DESC
LIMIT 1000;
