-- AMPLab Big Data Benchmark, "tiny" scale: user visits.
ATTACH TABLE datasets.amplab_uservisits_tiny UUID '34957955-f0d2-589c-a5f3-393531757d7f'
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
