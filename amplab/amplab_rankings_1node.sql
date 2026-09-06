-- AMPLab Big Data Benchmark, "1node" scale: page rankings.
ATTACH TABLE datasets.amplab_rankings_1node UUID '40500818-cd82-5780-a7cd-84811f42e7bd'
(
    pageURL String,
    pageRank UInt32,
    avgDuration UInt32
)
ENGINE = MergeTree
ORDER BY pageURL
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
