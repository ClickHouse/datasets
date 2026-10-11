-- Snowflake caches persistent data opportunistically in the workers' ephemeral storage. This is
-- how much of all reading that cache absorbed - the number that justifies disaggregated storage
-- being viable at all, because the S3 round trip is what it is avoiding.
SELECT
    formatReadableSize(sum(persistent_read_bytes_cache)) AS from_cache,
    formatReadableSize(sum(persistent_read_bytes_s3))    AS from_s3,
    round(100 * sum(persistent_read_bytes_cache)
          / (sum(persistent_read_bytes_cache) + sum(persistent_read_bytes_s3)), 2) AS cache_hit_pct_by_bytes,
    round(100 * sum(persistent_read_requests_cache)
          / (sum(persistent_read_requests_cache) + sum(persistent_read_requests_s3)), 2) AS cache_hit_pct_by_requests
FROM snowset_queries;
