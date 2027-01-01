-- Every failure on master in the last 24 hours, with the link to its report.
SELECT check_start_time, check_name, test_name, report_url
FROM clickhouse_ci_checks
WHERE check_start_time >= now() - INTERVAL 24 HOUR
    AND head_ref = 'master' AND startsWith(head_repo, 'ClickHouse/')
    AND test_status != 'SKIPPED'
    AND (test_status LIKE 'F%' OR test_status LIKE 'E%')
    AND check_status != 'success'
ORDER BY check_start_time DESC, check_name, test_name;
