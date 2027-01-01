-- The history of one test over a month: where it ran, how long it took, and how often it failed.
SELECT
    check_name,
    count() AS runs,
    countIf(test_status = 'SKIPPED') AS skipped,
    countIf(test_status LIKE 'F%' OR test_status LIKE 'E%') AS failed,
    round(avgIf(test_duration_ms, test_status != 'SKIPPED')) AS avg_ms,
    max(test_duration_ms) AS max_ms
FROM clickhouse_ci_checks
WHERE test_name = '00001_select_1' AND check_start_time >= today() - 30
GROUP BY check_name
ORDER BY runs DESC, check_name
LIMIT 1000;
