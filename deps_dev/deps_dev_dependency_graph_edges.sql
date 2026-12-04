-- Every edge of every resolved dependency graph: which version of which package pulled in
-- which other, and the requirement string that asked for it.
--
-- From Google's deps.dev export on BigQuery (bigquery-public-data.deps_dev_v1.DependencyGraphEdges), one
-- snapshot at a time; `snapshot` is the day that snapshot was taken. deps.dev's own generated
-- data is CC-BY 4.0; fields it aggregates from registries, GitHub, OSV and OpenSSF Scorecard
-- carry whatever licence their source does. See the README.
ATTACH TABLE datasets.deps_dev_dependency_graph_edges UUID '7860a309-5625-5310-8465-b51796f5705e'
(
    snapshot Date,
    system LowCardinality(String),
    name String,
    version String,
    requirement String,
    from_system LowCardinality(String),
    from_name String,
    from_version String,
    to_system LowCardinality(String),
    to_name String,
    to_version String
)
ENGINE = MergeTree
ORDER BY (system, name, version, from_name, to_name)
SETTINGS disk = 'datasets';
