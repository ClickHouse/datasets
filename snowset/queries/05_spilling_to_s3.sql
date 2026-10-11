-- Intermediate data that did not fit. A query spills first to local SSD and then, when that runs
-- out, to S3 - and the second one is dramatically more expensive. This is how often each happens
-- and what it costs in blocked time.
SELECT
    multiIf(int_data_write_bytes_s3 > 0, 'spilled to S3',
            int_data_write_bytes_local_ssd > 0, 'spilled to local SSD',
            'no spill') AS spill,
    count() AS queries,
    round(100 * count() / sum(count()) OVER (), 2) AS pct,
    round(quantile(0.5)(duration_total)) AS median_ms,
    round(quantile(0.99)(duration_total)) AS p99_ms,
    formatReadableSize(sum(int_data_write_bytes_local_ssd) + sum(int_data_write_bytes_s3)) AS spilled
FROM snowset_queries
GROUP BY spill ORDER BY queries DESC;
