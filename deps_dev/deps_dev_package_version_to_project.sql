-- Links a package version to the source project it is believed to come from. deps.dev does
-- not verify these links; `relation_provenance` says how each was arrived at.
--
-- From Google's deps.dev export on BigQuery (bigquery-public-data.deps_dev_v1.PackageVersionToProject), one
-- snapshot at a time; `snapshot` is the day that snapshot was taken. deps.dev's own generated
-- data is CC-BY 4.0; fields it aggregates from registries, GitHub, OSV and OpenSSF Scorecard
-- carry whatever licence their source does. See the README.
ATTACH TABLE datasets.deps_dev_package_version_to_project UUID '20a38ccb-4f38-5ff8-a73a-92ca674063f7'
(
    snapshot Date,
    system LowCardinality(String),
    name String,
    version String,
    project_type LowCardinality(String),
    project_name String,
    relation_provenance LowCardinality(String),
    relation_type LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (system, name, version, project_name)
SETTINGS disk = 'datasets';
