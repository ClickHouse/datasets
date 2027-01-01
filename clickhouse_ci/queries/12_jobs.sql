-- How long every job takes and how often it fails, in the last 30 days.
SELECT
    check_name,
    count() AS runs,
    round(quantile(0.5)(check_duration_ms) / 60000, 1) AS median_minutes,
    round(quantile(0.9)(check_duration_ms) / 60000, 1) AS p90_minutes,
    round(sum(check_duration_ms) / 3600000) AS hours,
    round(100 * countIf(check_status IN ('failure', 'error')) / count(), 1) AS failed_percent
FROM clickhouse_ci_checks
WHERE check_start_time >= today() - 30 AND test_name = ''
GROUP BY check_name
ORDER BY hours DESC
LIMIT 1000;
