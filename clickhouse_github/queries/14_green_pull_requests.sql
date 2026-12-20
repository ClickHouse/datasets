-- Green pull requests: open, with CI passing on the current head commit. In ClickHouse/ClickHouse, the
-- most recently finished first.
--
-- The CI writes its verdict into one comment per pull request (by `clickhouse-gh`, starting with
-- `CI automatic comment start :report:`) and keeps editing it: the commit it ran on, and a line
-- `**Summary:** ✅` (or ❌, or ⏳ while running). A verdict for an older commit does not count.
SELECT
    r.reported_at AS green_at,
    i.number,
    i.title,
    i.author,
    i.is_draft,
    i.additions,
    i.deletions,
    i.labels
FROM clickhouse_github_issues AS i FINAL
INNER JOIN
(
    SELECT number,
           max(updated_at) AS reported_at,
           argMax(body, updated_at) AS report
    FROM clickhouse_github_comments FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND author = 'clickhouse-gh' AND deleted = 0
        AND startsWith(body, '<!-- CI automatic comment start :report: -->')
    GROUP BY number
) AS r USING (number)
WHERE i.repo = 'ClickHouse/ClickHouse' AND i.type = 'PullRequest' AND i.state = 'OPEN'
    AND extract(r.report, '\*\*Summary:\*\* *(\S+)') = '✅'
    AND startsWith(i.head_sha, extract(r.report, 'commit \[([0-9a-f]+)\]'))
ORDER BY green_at DESC
LIMIT 1000;
