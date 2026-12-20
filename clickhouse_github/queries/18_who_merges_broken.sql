-- Who merges pull requests with red CI. In ClickHouse/ClickHouse, per merger: merged pull requests
-- with a CI verdict on their final commit, and how many of those verdicts were ❌ or still ⏳.
--
-- The verdict is the `**Summary:**` line of the CI report comment (see the green pull requests example),
-- counted only when it is for the final commit; the reports go back to June 2025. Red is not always
-- broken - a known flaky test fails the summary too - but it is what the merger saw. The ranking is by
-- the red share, over mergers with at least 20 such pull requests.
SELECT
    i.merged_by,
    count() AS merged,
    countIf(summary = '❌') AS red,
    countIf(summary = '⏳') AS pending,
    countIf(summary = '✅') AS green,
    round(100 * red / merged, 1) AS red_pct
FROM clickhouse_github_issues AS i FINAL
INNER JOIN
(
    SELECT number, argMax(body, updated_at) AS report
    FROM clickhouse_github_comments FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND author = 'clickhouse-gh' AND deleted = 0
        AND startsWith(body, '<!-- CI automatic comment start :report: -->')
    GROUP BY number
) AS r USING (number)
WHERE i.repo = 'ClickHouse/ClickHouse' AND i.type = 'PullRequest' AND i.state = 'MERGED'
    AND startsWith(i.head_sha, extract(r.report, 'commit \[([0-9a-f]+)\]'))
    AND (extract(r.report, '\*\*Summary:\*\* *(\S+)') AS summary) != ''
GROUP BY i.merged_by
HAVING merged >= 20
ORDER BY red_pct DESC, red DESC
LIMIT 1000;
