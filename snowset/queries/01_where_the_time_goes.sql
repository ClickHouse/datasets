-- The dataset's reason for existing: not how long queries took, but what they were waiting on.
-- Each prof_ column is time blocked on one thing, summed across worker processes, so this is the
-- fleet's aggregate time budget for a fortnight.
--
-- One scan, unpivoted with arrayJoin. The obvious shape - a SELECT per component joined by UNION
-- ALL - reads all 69 million rows once per component.
SELECT c.1 AS component, c.2 AS ms, bar(c.2, 0, 2000000000000, 50) AS chart
FROM (
    SELECT arrayJoin([
        ('CPU busy',                     sum(prof_cpu)),
        ('CPU idle',                     sum(prof_idle)),
        ('read: persistent from S3',     sum(prof_persistent_read_s3)),
        ('read: persistent from cache',  sum(prof_persistent_read_cache)),
        ('write: persistent to S3',      sum(prof_persistent_write_s3)),
        ('intermediate: local SSD',      sum(prof_int_data_read_local_ssd) + sum(prof_int_data_write_local_ssd)),
        ('intermediate: S3',             sum(prof_int_data_read_s3) + sum(prof_int_data_write_s3)),
        ('network: data exchange',       sum(prof_data_exchange_net)),
        ('network: control plane',       sum(prof_control_plane_msg)),
        ('filesystem metadata',          sum(prof_fs_meta)),
        ('mutex contention',             sum(prof_mutex))
    ]) AS c
    FROM snowset_queries
)
ORDER BY ms DESC;
