-- Content hashes of released artefacts, for finding which package version a file came from.
--
-- From Google's deps.dev export on BigQuery (bigquery-public-data.deps_dev_v1.PackageVersionHashes), one
-- snapshot at a time; `snapshot` is the day that snapshot was taken. deps.dev's own generated
-- data is CC-BY 4.0; fields it aggregates from registries, GitHub, OSV and OpenSSF Scorecard
-- carry whatever licence their source does. See the README.
ATTACH TABLE datasets.deps_dev_package_version_hashes UUID 'c8b24dc0-c493-5f0b-8532-e2480e2f355c'
(
    snapshot Date,
    hash String,
    hash_type LowCardinality(String),
    system LowCardinality(String),
    name String,
    version String
)
ENGINE = MergeTree
ORDER BY (hash, system, name, version)
SETTINGS disk = 'datasets';
