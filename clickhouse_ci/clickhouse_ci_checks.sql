-- Results of ClickHouse's continuous integration: one row per test in every run of every check, for each
-- commit of each pull request and of master. The same table as default.checks on play.clickhouse.com.
--
-- A check is a CI job, such as "Stateless tests (amd_tsan, parallel, 1/2)". Its rows hold the results of its
-- tests, and usually one more with an empty test_name for the job as a whole.
--
-- THE ORDER IS THE COMPRESSION. A test does the same thing hundreds of times a day, so the day, the
-- check and the test put equal names, statuses and messages side by side: 2.5 bytes a row on a day of February
-- 2026, against 12.7 in the order (pull_request_number, check_start_time, ...) that the source has.
-- It also makes the history of a test, or the failures of a day, quick to find. The skip indexes
-- lead from a pull request or a commit to its days, and past the blocks where no test failed: those
-- have only OK and SKIPPED, and FAIL and ERROR sort before both. (A set index says the same, and
-- took four fifths of the time of an insert.)
ATTACH TABLE datasets.clickhouse_ci_checks UUID '4732fac4-9fa8-52ea-8389-cd05cb690fa2'
(
    pull_request_number UInt32 COMMENT '0 for runs on a branch, such as master, rather than on a pull request' CODEC(ZSTD(1)),
    commit_sha LowCardinality(String) CODEC(ZSTD(1)),
    workflow_name LowCardinality(String) COMMENT 'PR, MasterCI, MergeQueueCI, ReleaseBranchCI, BackportPR, ... Empty before August 2026' CODEC(ZSTD(1)),
    check_name LowCardinality(String) COMMENT 'The CI job' CODEC(ZSTD(1)),
    check_status LowCardinality(String) COMMENT 'Result of the whole job: success, failure, error, ...' CODEC(ZSTD(1)),
    check_duration_ms UInt64 COMMENT 'Duration of the whole job' CODEC(T64('bit'), ZSTD(1)),
    check_start_time DateTime('UTC') COMMENT 'Start of the job, or of the test in the newer rows. 1970-01-01 if unknown' CODEC(ZSTD(1)),
    test_name LowCardinality(String) COMMENT 'Empty for the row about the job as a whole' CODEC(ZSTD(1)),
    test_status LowCardinality(String) COMMENT 'OK, FAIL, SKIPPED, ERROR, ... The spelling differs between kinds of tests' CODEC(ZSTD(1)),
    test_duration_ms UInt64 CODEC(T64('bit'), ZSTD(1)),
    report_url LowCardinality(String) COMMENT 'The report of the job, with logs' CODEC(ZSTD(1)),
    pull_request_url LowCardinality(String) CODEC(ZSTD(1)),
    commit_url LowCardinality(String) CODEC(ZSTD(1)),
    task_url LowCardinality(String) COMMENT 'The job in GitHub Actions' CODEC(ZSTD(1)),
    base_ref LowCardinality(String) COMMENT 'The branch the pull request is for' CODEC(ZSTD(1)),
    base_repo LowCardinality(String) CODEC(ZSTD(1)),
    head_ref LowCardinality(String) COMMENT 'The branch that was tested' CODEC(ZSTD(1)),
    head_repo LowCardinality(String) COMMENT 'The repository of that branch: a fork for outside contributions' CODEC(ZSTD(1)),
    test_context_raw String COMMENT 'Output of the test, mostly of failed ones' CODEC(ZSTD(3)),
    instance_type LowCardinality(String) COMMENT 'Type of the EC2 machine' CODEC(ZSTD(1)),
    instance_id LowCardinality(String) CODEC(ZSTD(1)),
    attributes JSON COMMENT 'Measurements of the machine, the job and the workflow, in the newer rows. Empty for the tests' CODEC(ZSTD(1)),
    INDEX test_status_index test_status TYPE minmax GRANULARITY 1,
    INDEX pull_request_number_index pull_request_number TYPE bloom_filter(0.01) GRANULARITY 16,
    INDEX commit_sha_index commit_sha TYPE bloom_filter(0.01) GRANULARITY 16
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(check_start_time)
ORDER BY (toDate(check_start_time), check_name, test_name, pull_request_number, commit_sha, check_start_time)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
