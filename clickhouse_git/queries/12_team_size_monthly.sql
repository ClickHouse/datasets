-- Team size per month. The number of authors who committed in at least four different weeks of the
-- month - people working on ClickHouse regularly rather than sending a single change.
--
-- Weeks start on Monday, and a week that straddles two months counts in both, so a month holds
-- four to six of them. The current month is incomplete and starts low. Bots and AI agents are left
-- out, as in the contributors query.
SELECT month, countIf(weeks >= 4) AS team_size, count() AS contributors
FROM
(
    SELECT toStartOfMonth(time) AS month, author, uniqExact(toMonday(time)) AS weeks
    FROM clickhouse_commits
    WHERE time >= '2008-01-01'
      AND NOT match(author, '(?i)\\[bot\\]|\\bbot\\b|robot|\\s(AI|Agent)$|^Claude$')
    GROUP BY month, author
)
GROUP BY month
ORDER BY month
FORMAT Chart;
