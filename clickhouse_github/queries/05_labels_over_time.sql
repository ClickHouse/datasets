-- How labels are used, by month: added, removed, and by whom (people or bots). Removals are
-- invisible on a GitHub issue once made; here they are events like any other.
SELECT
    toStartOfMonth(time) AS month,
    label,
    countIf(type = 'labeled') AS added,
    countIf(type = 'unlabeled') AS removed,
    uniqExact(actor) AS by_people,
    topK(3)(actor) AS mostly_by
FROM clickhouse_github_events FINAL
WHERE type IN ('labeled', 'unlabeled') AND repo = 'ClickHouse/ClickHouse'
GROUP BY month, label
ORDER BY month DESC, added + removed DESC
LIMIT 1000;
