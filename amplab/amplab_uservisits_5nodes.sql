-- AMPLab Big Data Benchmark, "5nodes" scale: user visits.
ATTACH TABLE datasets.amplab_uservisits_5nodes UUID 'b57d25ef-8c6f-52ec-b962-63c1daa04d53'
(
    sourceIP String,
    destinationURL String,
    visitDate Date,
    adRevenue Float32,
    UserAgent String,
    cCode FixedString(3),
    lCode FixedString(6),
    searchWord String,
    duration UInt32
)
ENGINE = MergeTree
ORDER BY (visitDate, sourceIP)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
