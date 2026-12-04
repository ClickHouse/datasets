-- Resolved dependencies: one row per package version and each version it resolves to,
-- directly or transitively. `minimum_depth` is 1 for a direct dependency.
--
-- From Google's deps.dev export on BigQuery (bigquery-public-data.deps_dev_v1.Dependencies), one
-- snapshot at a time; `snapshot` is the day that snapshot was taken. deps.dev's own generated
-- data is CC-BY 4.0; fields it aggregates from registries, GitHub, OSV and OpenSSF Scorecard
-- carry whatever licence their source does. See the README.
ATTACH TABLE datasets.deps_dev_dependencies UUID 'bc6c4d73-c896-5091-a04a-f58a9d97bf82'
(
    snapshot Date,
    system LowCardinality(String),
    name String,
    version String,
    dep_system LowCardinality(String),
    dep_name String,
    dep_version String,
    minimum_depth UInt16
)
ENGINE = MergeTree
ORDER BY (system, name, version, dep_name, dep_version)
SETTINGS disk = 'datasets';
