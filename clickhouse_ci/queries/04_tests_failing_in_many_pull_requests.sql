-- Tests that failed in more than one pull request in the last 24 hours: rarely the fault of all of them.
SELECT
    count(),
    uniqExact(commit_sha) AS commits,
    uniqExact(pull_request_number) AS prs,
    any(check_name),
    test_name,
    any(report_url)
FROM clickhouse_ci_checks
WHERE check_start_time >= now() - INTERVAL 24 HOUR
    AND startsWith(head_repo, 'ClickHouse/') AND pull_request_number != 0
    AND test_status != 'SKIPPED'
    AND (test_status LIKE 'F%' OR test_status LIKE 'E%')
    AND check_status != 'success'
GROUP BY test_name WITH TOTALS
HAVING prs > 1
ORDER BY count() DESC, commits DESC;
