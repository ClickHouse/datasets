-- Where execution time goes by relational operator. Useful as a sanity check on any engine's own
-- profile: this is what the mix looks like across every customer of a production warehouse for a
-- fortnight, rather than across one benchmark.
SELECT 'table scan' AS operator, sum(prof_scan_rso) AS ms UNION ALL
SELECT 'external scan',          sum(prof_xt_scan_rso)   UNION ALL
SELECT 'projection',             sum(prof_proj_rso)      UNION ALL
SELECT 'filter',                 sum(prof_filter_rso)    UNION ALL
SELECT 'hash join',              sum(prof_hj_rso)        UNION ALL
SELECT 'band join',              sum(prof_band_rso)      UNION ALL
SELECT 'aggregate',              sum(prof_agg_rso)       UNION ALL
SELECT 'sort',                   sum(prof_sort_rso)      UNION ALL
SELECT 'bloom filter',           sum(prof_bloom_rso)     UNION ALL
SELECT 'buffer',                 sum(prof_buf_rso)       UNION ALL
SELECT 'flatten',                sum(prof_flat_rso)      UNION ALL
SELECT 'percentile',             sum(prof_percentile_rso) UNION ALL
SELECT 'user-defined table fn',  sum(prof_udtf_rso)      UNION ALL
SELECT 'DML',                    sum(prof_dml_rso)       UNION ALL
SELECT 'result',                 sum(prof_res_rso)
FROM snowset_queries
ORDER BY ms DESC;
