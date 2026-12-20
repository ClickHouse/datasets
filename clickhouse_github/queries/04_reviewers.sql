-- Who reviews pull requests in ClickHouse/ClickHouse, and how. Approvals, requests for changes, plain
-- comments and line comments per reviewer. Bots (GitHub Apps such as the AI reviewers, and the CI's
-- `robot-*` accounts) are left out.
SELECT
    actor,
    countIf(type = 'reviewed' AND state = 'APPROVED') AS approved,
    countIf(type = 'reviewed' AND state = 'CHANGES_REQUESTED') AS changes_requested,
    countIf(type = 'reviewed' AND state = 'COMMENTED') AS commented,
    countIf(type = 'review_commented') AS line_comments,
    uniqExactIf(number, type IN ('reviewed', 'review_commented')) AS pull_requests
FROM clickhouse_github_events FINAL
WHERE repo = 'ClickHouse/ClickHouse' AND type IN ('reviewed', 'review_commented')
    AND actor NOT IN (SELECT login FROM clickhouse_github_users WHERE type = 'Bot')
    AND NOT startsWith(actor, 'robot-')
GROUP BY actor
ORDER BY approved + changes_requested + commented DESC
LIMIT 1000;
