-- Revert rate by pull request author. In ClickHouse/ClickHouse, per author: pull requests merged, how
-- many of them were reverted later, and the share.
--
-- A revert is a merged `Revert "..."` pull request; the one it reverted is named in the
-- `Reverts ClickHouse/ClickHouse#N` line GitHub's revert button writes, or else is the last one merged
-- under the same title (see the example of reverted pull requests not reintroduced). Reverts,
-- backports and cherry picks do not count as authored pull requests, and bots are left out. Authors
-- with fewer than 50 merged pull requests are not shown.
WITH
merged AS
(
    SELECT number, title, author, merged_at,
           toUInt32OrZero(extract(body, '^Reverts ClickHouse/ClickHouse#(\d+)')) AS reverts
    FROM clickhouse_github_issues FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state = 'MERGED'
),
reverted AS
(
    SELECT DISTINCT if(r.reverts != 0, r.reverts, t.number) AS number
    FROM merged AS r
    LEFT JOIN
    (
        SELECT title, argMax(number, merged_at) AS number FROM merged GROUP BY title
    ) AS t ON t.title = extract(r.title, '^Revert "(.*)"$')
    WHERE startsWith(r.title, 'Revert "') AND NOT startsWith(r.title, 'Revert "Revert')
)
SELECT
    author,
    count() AS merged_pull_requests,
    countIf(number IN (SELECT number FROM reverted)) AS reverted,
    round(100 * reverted / merged_pull_requests, 2) AS revert_pct,
    min(merged_at) AS first_merged,
    max(merged_at) AS last_merged
FROM merged
WHERE NOT match(title, '^(Revert|Backport|Cherry pick)')
    AND author NOT IN (SELECT login FROM clickhouse_github_users WHERE type = 'Bot')
    AND NOT startsWith(author, 'robot-')
GROUP BY author
HAVING merged_pull_requests >= 50
ORDER BY revert_pct DESC, reverted DESC
LIMIT 1000;
