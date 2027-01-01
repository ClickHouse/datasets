-- The share of commits of master without a single failure in the last 24 hours.
WITH (test_status LIKE 'F%' OR test_status LIKE 'E%') AND check_status != 'success' AS fail
SELECT
    uniqExactIf(commit_sha, fail) AS failed,
    uniqExact(commit_sha) AS total,
    round(1 - failed / total, 2) AS kpi
FROM clickhouse_ci_checks
WHERE check_start_time >= now() - INTERVAL 24 HOUR AND head_ref = 'master' AND startsWith(head_repo, 'ClickHouse/');
