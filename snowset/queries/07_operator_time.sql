-- Where execution time goes by relational operator, across every customer of a production
-- warehouse for a fortnight - rather than across one benchmark. Useful as a reality check on any
-- engine's own operator profile.
SELECT c.1 AS operator, c.2 AS ms, bar(c.2, 0, 500000000000, 50) AS chart
FROM (
    SELECT arrayJoin([
        ('table scan',            sum(prof_scan_rso)),
        ('external scan',         sum(prof_xt_scan_rso)),
        ('projection',            sum(prof_proj_rso)),
        ('filter',                sum(prof_filter_rso)),
        ('hash join',             sum(prof_hj_rso)),
        ('band join',             sum(prof_band_rso)),
        ('aggregate',             sum(prof_agg_rso)),
        ('sort',                  sum(prof_sort_rso)),
        ('bloom filter',          sum(prof_bloom_rso)),
        ('buffer',                sum(prof_buf_rso)),
        ('flatten',               sum(prof_flat_rso)),
        ('percentile',            sum(prof_percentile_rso)),
        ('user-defined table fn', sum(prof_udtf_rso)),
        ('DML',                   sum(prof_dml_rso)),
        ('result',                sum(prof_res_rso))
    ]) AS c
    FROM snowset_queries
)
ORDER BY ms DESC;
