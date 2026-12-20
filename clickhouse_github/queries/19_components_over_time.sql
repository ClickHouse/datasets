-- Pull requests per component, week by week. In ClickHouse/ClickHouse, for the twelve components with
-- the most pull requests, by the `comp-*` labels; a pull request labelled with two components counts
-- for both.
--
-- Component labels came into general use in September 2026 (before that, fewer than one pull request
-- in ten has one; since, two in three), so the chart starts there. The current week is left out
-- until it is over.
SELECT
    toMonday(created_at) AS week,
    component,
    count() AS pull_requests
FROM clickhouse_github_issues FINAL
ARRAY JOIN labels AS component
WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest'
    AND created_at >= '2026-09-01' AND week < toMonday(now())
    AND component IN
    (
        SELECT label FROM clickhouse_github_issues FINAL
        ARRAY JOIN labels AS label
        WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND startsWith(label, 'comp-')
            AND created_at >= '2026-09-01'
        GROUP BY label
        ORDER BY count() DESC
        LIMIT 12
    )
GROUP BY week, component
ORDER BY week, component
FORMAT Chart
SETTINGS chart_series = 'component', chart_y = 'pull_requests';
