-- Failed tests per million, by day: on master, where the code has been reviewed and tested, and in pull requests.
SELECT
    toDate(check_start_time) AS day,
    if(pull_request_number = 0, 'master', 'pull requests') AS series,
    round(1e6 * countIf((test_status LIKE 'F%' OR test_status LIKE 'E%') AND check_status != 'success') / count(), 2) AS failures_per_million
FROM clickhouse_ci_checks
WHERE check_start_time >= today() - 30 AND check_start_time < today()
    AND (pull_request_number != 0 OR head_ref = 'master')
    AND test_status != 'SKIPPED'
GROUP BY day, series
ORDER BY day, series
FORMAT Chart;
