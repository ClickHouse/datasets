-- Failed tests per million on master in the last 24 hours.
SELECT round(sum((test_status LIKE 'F%' OR test_status LIKE 'E%') AND check_status != 'success') / count() * 1000000, 2) AS ppm
FROM clickhouse_ci_checks
WHERE check_start_time >= now() - INTERVAL 24 HOUR
    AND head_ref = 'master' AND startsWith(head_repo, 'ClickHouse/')
    AND test_status != 'SKIPPED';
