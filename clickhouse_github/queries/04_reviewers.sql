-- Who reviews pull requests in ClickHouse/ClickHouse, and how. Approvals, requests for changes, plain
-- comments and line comments per reviewer; the AI review bots `clickhouse-gh` and `coderabbitai`, which
-- review nearly every pull request, are left out.
SELECT
    actor,
    countIf(type = 'reviewed' AND state = 'APPROVED') AS approved,
    countIf(type = 'reviewed' AND state = 'CHANGES_REQUESTED') AS changes_requested,
    countIf(type = 'reviewed' AND state = 'COMMENTED') AS commented,
    countIf(type = 'review_commented') AS line_comments,
    uniqExactIf(number, type IN ('reviewed', 'review_commented')) AS pull_requests
FROM clickhouse_github_events FINAL
WHERE repo = 'ClickHouse/ClickHouse' AND type IN ('reviewed', 'review_commented')
    AND actor NOT IN ('clickhouse-gh', 'coderabbitai')
GROUP BY actor
ORDER BY approved + changes_requested + commented DESC
LIMIT 1000;
