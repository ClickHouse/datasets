-- The tests that took the most machine time in the last week.
SELECT
    test_name,
    any(check_name) AS example_check,
    count() AS runs,
    round(sum(test_duration_ms) / 3600000, 1) AS hours,
    round(avg(test_duration_ms) / 1000, 1) AS avg_seconds,
    round(max(test_duration_ms) / 1000, 1) AS max_seconds
FROM clickhouse_ci_checks
WHERE check_start_time >= today() - 7 AND test_name != ''
    AND (check_name LIKE 'Stateless%' OR check_name LIKE 'Integration%')
GROUP BY test_name
ORDER BY hours DESC
LIMIT 1000;
