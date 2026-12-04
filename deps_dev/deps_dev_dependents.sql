-- The inverse of deps_dev_dependencies - which versions depend on a given version - plus
-- `dependent_is_highest_release_with_resolution`, which this table has and that one does not,
-- so it is imported rather than derived.
--
-- From Google's deps.dev export on BigQuery (bigquery-public-data.deps_dev_v1.Dependents), one
-- snapshot at a time; `snapshot` is the day that snapshot was taken. deps.dev's own generated
-- data is CC-BY 4.0; fields it aggregates from registries, GitHub, OSV and OpenSSF Scorecard
-- carry whatever licence their source does. See the README.
ATTACH TABLE datasets.deps_dev_dependents UUID '7c75cddd-f069-5b1e-903e-70d874abe357'
(
    snapshot Date,
    system LowCardinality(String),
    name String,
    version String,
    dependent_system LowCardinality(String),
    dependent_name String,
    dependent_version String,
    minimum_depth UInt16,
    dependent_is_highest_release_with_resolution Bool
)
ENGINE = MergeTree
ORDER BY (system, name, version, dependent_name, dependent_version)
SETTINGS disk = 'datasets';
