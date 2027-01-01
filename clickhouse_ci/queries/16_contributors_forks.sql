-- Pull requests from forks: how much testing each took in the last 30 days.
SELECT
    head_repo,
    uniqExact(pull_request_number) AS prs,
    uniqExact(commit_sha) AS commits,
    count() AS jobs,
    round(sum(check_duration_ms) / 3600000) AS hours
FROM clickhouse_ci_checks
WHERE check_start_time >= today() - 30 AND test_name = ''
    AND pull_request_number != 0 AND NOT startsWith(head_repo, 'ClickHouse/')
GROUP BY head_repo
ORDER BY prs DESC, commits DESC, head_repo
LIMIT 1000;
