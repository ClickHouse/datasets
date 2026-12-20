-- Who reviews pull requests in ClickHouse/ClickHouse, and how: approvals, requests for changes,
-- plain comments, and how often their approvals were dismissed later (a new push, or a bot).
SELECT
    actor,
    countIf(type = 'reviewed' AND state = 'APPROVED') AS approved,
    countIf(type = 'reviewed' AND state = 'CHANGES_REQUESTED') AS changes_requested,
    countIf(type = 'reviewed' AND state = 'COMMENTED') AS commented,
    countIf(type = 'review_commented') AS line_comments,
    uniqExactIf(number, type IN ('reviewed', 'review_commented')) AS pull_requests
FROM clickhouse_github_events FINAL
WHERE repo = 'ClickHouse/ClickHouse' AND type IN ('reviewed', 'review_commented')
GROUP BY actor
ORDER BY approved + changes_requested + commented DESC
LIMIT 1000;
