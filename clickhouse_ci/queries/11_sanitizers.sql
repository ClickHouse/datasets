-- Which builds find the most: failed tests per million in the last week, for each build of the functional and integration tests.
SELECT
    splitByString(' (', check_name)[1] AS tests,
    extract(check_name, '\(((?:amd|arm)_\w+)') AS build,
    count() AS runs,
    uniqExactIf(test_name, failed) AS tests_that_failed,
    round(1e6 * countIf(failed) / runs, 1) AS failures_per_million,
    round(avg(test_duration_ms)) AS avg_ms
FROM
(
    SELECT *, (test_status LIKE 'F%' OR test_status LIKE 'E%') AND check_status != 'success' AS failed
    FROM clickhouse_ci_checks
    WHERE check_start_time >= today() - 7 AND test_status != 'SKIPPED' AND test_name != ''
        AND (check_name LIKE 'Stateless tests (%' OR check_name LIKE 'Integration tests (%')
)
GROUP BY tests, build
ORDER BY failures_per_million DESC
LIMIT 1000;
