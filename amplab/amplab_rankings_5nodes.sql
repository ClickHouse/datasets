-- AMPLab Big Data Benchmark, "5nodes" scale: page rankings.
ATTACH TABLE datasets.amplab_rankings_5nodes UUID 'f5593216-a8c8-5c4d-a2c3-5456898f7a83'
(
    pageURL String,
    pageRank UInt32,
    avgDuration UInt32
)
ENGINE = MergeTree
ORDER BY pageURL
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
