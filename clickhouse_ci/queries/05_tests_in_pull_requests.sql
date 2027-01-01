-- How many tests were run for pull requests in the last 24 hours.
SELECT count(), uniqExact(commit_sha) AS commits, uniqExact(pull_request_number) AS prs
FROM clickhouse_ci_checks
WHERE check_start_time >= now() - INTERVAL 24 HOUR
    AND startsWith(head_repo, 'ClickHouse/') AND pull_request_number != 0
    AND test_status != 'SKIPPED';
