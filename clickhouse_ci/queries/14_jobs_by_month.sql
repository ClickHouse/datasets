-- Jobs by month since 2021, on pull requests and on branches.
--
-- The row with an empty test_name stands for the job, and the order of the table makes those rows quick to find.
SELECT
    toStartOfMonth(check_start_time) AS month,
    if(pull_request_number = 0, 'branches', 'pull requests') AS series,
    count() AS jobs
FROM clickhouse_ci_checks
WHERE check_start_time >= '2021-11-01' AND check_start_time < toStartOfMonth(now()) AND test_name = ''
GROUP BY month, series
ORDER BY month, series
FORMAT Chart;
