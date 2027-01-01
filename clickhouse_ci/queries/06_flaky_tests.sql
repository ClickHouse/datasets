-- Flaky tests: failed on several commits of master and in several pull requests in 30 days, and still in the last week.
WITH pull_request_number = 0 AND head_ref = 'master' AS is_master
SELECT
    count(),
    sum(is_master) AS failures_on_master,
    uniqExactIf(commit_sha, is_master) AS commits_on_master,
    max(check_start_time) AS last,
    uniqExact(commit_sha) AS commits,
    uniqExact(pull_request_number) AS prs,
    uniqExact(toDate(check_start_time)) AS days,
    any(check_name),
    test_name,
    any(report_url)
FROM clickhouse_ci_checks
WHERE check_start_time >= now() - INTERVAL 30 DAY
    AND startsWith(head_repo, 'ClickHouse/')
    AND test_status != 'SKIPPED'
    AND (test_status LIKE 'F%' OR test_status LIKE 'E%')
    AND check_status != 'success'
GROUP BY test_name
HAVING prs > 1 AND commits_on_master > 1 AND last >= now() - INTERVAL 7 DAY
ORDER BY days DESC, commits_on_master DESC;
