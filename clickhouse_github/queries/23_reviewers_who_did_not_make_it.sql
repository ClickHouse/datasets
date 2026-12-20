-- Reviewers who didn't make it: assigned themselves to someone else's pull request, then neither said
-- anything nor merged it. In ClickHouse/ClickHouse, per person: the pull requests of others they took
-- on by assigning themselves, and on how many of those they wrote no comment, review or line comment
-- and were not the one to merge it.
--
-- Only finished pull requests (merged or closed) count, as an open one may still get its review. Bots
-- are left out, and so are people who assigned themselves to fewer than 20 pull requests.
WITH
taken AS
(
    SELECT DISTINCT e.number AS number, e.actor AS person, i.merged_by AS merged_by, i.state AS state
    FROM clickhouse_github_events AS e FINAL
    INNER JOIN
    (
        SELECT number, author, merged_by, state FROM clickhouse_github_issues FINAL
        WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state != 'OPEN'
    ) AS i USING (number)
    WHERE e.repo = 'ClickHouse/ClickHouse' AND e.type = 'assigned'
        AND e.actor = e.target AND e.actor != i.author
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
    t.person,
    count() AS self_assigned,
    countIf(w.person = '' AND t.merged_by != t.person) AS did_not_make_it,
    round(100 * did_not_make_it / self_assigned, 1) AS did_not_make_it_pct,
    countIf(w.person = '' AND t.merged_by != t.person AND t.state = 'MERGED') AS merged_by_someone_else,
    countIf(w.person = '' AND t.state = 'CLOSED') AS closed_unmerged
FROM taken AS t
LEFT JOIN wrote AS w ON w.number = t.number AND w.person = t.person
GROUP BY t.person
HAVING self_assigned >= 20
ORDER BY did_not_make_it DESC
LIMIT 1000;
