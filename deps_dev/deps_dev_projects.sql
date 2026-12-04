-- Source projects behind the packages: stars, forks, open issues and OSS-Fuzz coverage.
-- Counts are 0 where the source reported nothing, which is not distinguished from a real zero.
--
-- From Google's deps.dev export on BigQuery (bigquery-public-data.deps_dev_v1.Projects), one
-- snapshot at a time; `snapshot` is the day that snapshot was taken. deps.dev's own generated
-- data is CC-BY 4.0; fields it aggregates from registries, GitHub, OSV and OpenSSF Scorecard
-- carry whatever licence their source does. See the README.
ATTACH TABLE datasets.deps_dev_projects UUID '2a88f0d3-df3b-5990-91b4-bd5f84ba01a0'
(
    snapshot Date,
    type LowCardinality(String),
    name String,
    open_issues_count UInt32,
    stars_count UInt32,
    forks_count UInt32,
    licenses Array(String),
    description String,
    homepage String,
    ossfuzz_line_count UInt64,
    ossfuzz_line_cover_count UInt64,
    ossfuzz_date Date,
    ossfuzz_config_url String
)
ENGINE = MergeTree
ORDER BY (type, name)
SETTINGS disk = 'datasets';
