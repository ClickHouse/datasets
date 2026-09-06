-- AMPLab Big Data Benchmark, "tiny" scale: page rankings.
ATTACH TABLE datasets.amplab_rankings_tiny UUID 'cd3f3b2b-c77a-5cfc-bb00-f37387d02fdb'
(
    pageURL String,
    pageRank UInt32,
    avgDuration UInt32
)
ENGINE = MergeTree
ORDER BY pageURL
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
