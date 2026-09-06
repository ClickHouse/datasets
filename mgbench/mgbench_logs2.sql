-- MgBench: web server access logs.
ATTACH TABLE datasets.mgbench_logs2 UUID 'c9caa439-8ef6-5d40-aba8-7f77c8c697d4'
(
    log_time DateTime,
    client_ip IPv4,
    request String,
    status_code UInt16,
    object_size UInt64
)
ENGINE = MergeTree
ORDER BY log_time
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
