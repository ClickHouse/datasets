-- AMPLab Big Data Benchmark, "1node" scale: user visits.
ATTACH TABLE datasets.amplab_uservisits_1node UUID '9d09ad53-1e14-5691-8651-9c3ac7287943'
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
