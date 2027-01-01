-- Tests that have been failing on master, now and then, for three months or more within the last year.
SELECT
    extract(test_name, '^[^/]+') AS test,
    uniqExact(toStartOfMonth(check_start_time)) AS months,
    max(check_start_time) AS last,
    argMax(report_url, check_start_time)
FROM clickhouse_ci_checks
WHERE pull_request_number = 0 AND head_ref = 'master'
    AND check_start_time >= now() - INTERVAL 1 YEAR
    AND startsWith(head_repo, 'ClickHouse/')
    AND test_status != 'SKIPPED'
    AND (test_status LIKE 'F%' OR test_status LIKE 'E%')
    AND check_status != 'success'
    AND (check_name LIKE '%Stateless%' OR check_name LIKE '%Integration%') AND match(test_name, '^(test_|\d+_)')
    AND check_name NOT LIKE '%amd\_cfi%' AND check_name NOT LIKE '%amd\_llvm\_coverage%'
GROUP BY test
HAVING months >= 3 AND last >= now() - INTERVAL 1 MONTH
ORDER BY last DESC;
