-- How well the jobs use their machines, in the last week: the more a job uses of neither processor, memory nor disk, the smaller its machine could be.
SELECT
    check_name,
    count() AS runs,
    any(instance_type) AS machine,
    any(attributes.host_cpu_count::UInt32) AS cpus,
    round(avg(attributes.host_cpu_avg_pct::Float64), 1) AS cpu_percent,
    round(avg(attributes.host_iowait_avg_pct::Float64), 1) AS iowait_percent,
    round(max(attributes.host_mem_peak_pct::Float64), 1) AS max_memory_percent,
    round(max(attributes.host_disk_peak_pct::Float64), 1) AS max_disk_percent
FROM clickhouse_ci_checks
WHERE check_start_time >= today() - 7 AND test_name = '' AND attributes.host_cpu_count IS NOT NULL
GROUP BY check_name
HAVING runs >= 10
ORDER BY cpu_percent, check_name
LIMIT 1000;
