-- Every result ever published in ClickBench: one row per result file of github.com/ClickHouse/ClickBench,
-- <directory>/results/<date>/<name>.json. The same table as clickbench.results on play.clickhouse.com.
ATTACH TABLE datasets.clickbench_results UUID '439fc1b3-170b-5174-a25f-8fdc526cd233'
(
    source String COMMENT 'Path of the result file in the repository',
    blob String COMMENT 'Git blob id of the content of the file',
    directory LowCardinality(String) COMMENT 'Directory of the system. An entry of the website is a pair (directory, name), and its history is the rows with different file_date',
    name LowCardinality(String) COMMENT 'Name of the result file, usually the machine, such as c6a.4xlarge.json',
    file_date Date COMMENT 'Date of the run, from the name of the dated directory',
    system LowCardinality(String) COMMENT 'Display name of the system at the time of the run',
    date Date COMMENT 'Date stated in the file, or file_date if there is none',
    machine LowCardinality(String) COMMENT 'Instance type, or the size of the cloud service',
    cluster_size LowCardinality(String) COMMENT 'Number of nodes, or a word for some of the cloud services, such as serverless',
    proprietary LowCardinality(String) COMMENT 'yes, no, or empty in the files without it',
    hardware LowCardinality(String) COMMENT 'cpu or gpu, or empty in the files without it',
    tuned LowCardinality(String) COMMENT 'Whether the system was tuned for the benchmark: yes, no, or empty in the files without it',
    tags Array(LowCardinality(String)) COMMENT 'Language, architecture and compatibility. historical marks results that the website does not list',
    comment String,
    load_time Nullable(Float64) COMMENT 'Seconds to load the data. 0 for the systems that read the files in place',
    data_size Nullable(UInt64) COMMENT 'Size of the loaded data in bytes',
    concurrent_qps Nullable(Float64) COMMENT 'Queries per second in the concurrent test. NULL where it was not run or gave no result',
    concurrent_error_ratio Nullable(Float64) COMMENT 'Share of failed queries in the concurrent test',
    startup_time Nullable(Float64) COMMENT 'Seconds to start the system with the data loaded. NULL where it was not measured',
    result Array(Array(Nullable(Float64))) COMMENT 'For each of the 43 queries, the seconds of the three runs: [cold, hot, hot]. NULL for a failed query',
    error String COMMENT 'Why the run has no result. Empty for the successful runs'
)
ENGINE = MergeTree
ORDER BY (directory, name, file_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
