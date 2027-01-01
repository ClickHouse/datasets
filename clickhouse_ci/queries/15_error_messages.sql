-- The error codes in the output of failed tests, in the last week.
SELECT
    extract(test_context_raw, 'DB::(?:\w*Exception)[^\n]*?\(([A-Z][A-Z_]{4,})\)') AS error,
    count() AS failures,
    uniqExact(test_name) AS tests,
    uniqExact(pull_request_number) AS prs,
    any(test_name) AS example_test,
    any(report_url) AS example_report
FROM clickhouse_ci_checks
WHERE check_start_time >= today() - 7
    AND (test_status LIKE 'F%' OR test_status LIKE 'E%')
    AND check_status != 'success'
GROUP BY error
HAVING error != ''
ORDER BY tests DESC, failures DESC
LIMIT 1000;
