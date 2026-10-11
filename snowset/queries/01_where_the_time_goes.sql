-- The dataset's reason for existing: not how long queries took, but what they were waiting on.
-- Each prof_ column is time blocked on one thing, summed across worker processes, so this is the
-- fleet's aggregate time budget.
SELECT
    'CPU busy'                AS component, sum(prof_cpu)                  AS ms UNION ALL
SELECT 'CPU idle',                          sum(prof_idle)                        UNION ALL
SELECT 'read: persistent from S3',          sum(prof_persistent_read_s3)          UNION ALL
SELECT 'read: persistent from cache',       sum(prof_persistent_read_cache)       UNION ALL
SELECT 'write: persistent to S3',           sum(prof_persistent_write_s3)         UNION ALL
SELECT 'intermediate data: local SSD',      sum(prof_int_data_read_local_ssd) + sum(prof_int_data_write_local_ssd) UNION ALL
SELECT 'intermediate data: S3',             sum(prof_int_data_read_s3) + sum(prof_int_data_write_s3)               UNION ALL
SELECT 'network: data exchange',            sum(prof_data_exchange_net)           UNION ALL
SELECT 'network: control plane',            sum(prof_control_plane_msg)           UNION ALL
SELECT 'filesystem metadata',               sum(prof_fs_meta)                     UNION ALL
SELECT 'mutex contention',                  sum(prof_mutex)
FROM snowset_queries
ORDER BY ms DESC;
