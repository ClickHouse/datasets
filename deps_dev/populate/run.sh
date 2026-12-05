#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 10G
# mode: once
# timeout: 48h
# The flat half of Google's deps.dev export: 36.5 billion of its 36.9 billion rows, read by the
# server straight out of BigQuery through the Storage Read API.
#
# Smallest table first, so a schema or credential problem shows up in seconds rather than after
# an hour of the dependency graph. The two 8.5-billion-row tables and the 18.5-billion-row edge
# table are last.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
mkdir -p "$WORK_DIR"

require_config BQ_BILLING_PROJECT
export BQ_BILLING_PROJECT
# Fail here rather than on the first shard: without this setting every read silently falls back
# to `tabledata.list`, which is 16,700 rows/s and would take months for this.
[ "$(ch_query "SELECT count() FROM system.settings WHERE name = 'bigquery_use_storage_read_api'")" = 1 ] \
    || die "this server has no bigquery_use_storage_read_api (ClickHouse#137565); it is $(ch_query 'SELECT version()')"

log "deps.dev snapshot: $(deps_dev_snapshot)"

deps_dev_load deps_dev_projects Projects "
    toDate(SnapshotAt) AS snapshot, Type AS type, Name AS name,
    ifNull(OpenIssuesCount, 0)::UInt32 AS open_issues_count,
    ifNull(StarsCount, 0)::UInt32 AS stars_count,
    ifNull(ForksCount, 0)::UInt32 AS forks_count,
    Licenses AS licenses,
    ifNull(Description, '') AS description,
    ifNull(Homepage, '') AS homepage,
    ifNull(OSSFuzz.LineCount, 0)::UInt64 AS ossfuzz_line_count,
    ifNull(OSSFuzz.LineCoverCount, 0)::UInt64 AS ossfuzz_line_cover_count,
    ifNull(toDate(OSSFuzz.Date), toDate('1970-01-01')) AS ossfuzz_date,
    ifNull(OSSFuzz.ConfigURL, '') AS ossfuzz_config_url" none

deps_dev_load deps_dev_package_version_to_project PackageVersionToProject "
    toDate(SnapshotAt) AS snapshot, System AS system, Name AS name, Version AS version,
    ProjectType AS project_type, ProjectName AS project_name,
    RelationProvenance AS relation_provenance, RelationType AS relation_type" system

deps_dev_load deps_dev_package_version_hashes PackageVersionHashes "
    toDate(SnapshotAt) AS snapshot, hex(Hash) AS hash, HashType AS hash_type,
    System AS system, Name AS name, Version AS version" none

deps_dev_load deps_dev_dependencies Dependencies "
    toDate(SnapshotAt) AS snapshot, System AS system, Name AS name, Version AS version,
    Dependency.System AS dep_system, Dependency.Name AS dep_name, Dependency.Version AS dep_version,
    ifNull(MinimumDepth, 0)::UInt16 AS minimum_depth" system

deps_dev_load deps_dev_dependents Dependents "
    toDate(SnapshotAt) AS snapshot, System AS system, Name AS name, Version AS version,
    Dependent.System AS dependent_system, Dependent.Name AS dependent_name,
    Dependent.Version AS dependent_version,
    ifNull(MinimumDepth, 0)::UInt16 AS minimum_depth,
    ifNull(DependentIsHighestReleaseWithResolution, false) AS dependent_is_highest_release_with_resolution" system

deps_dev_load deps_dev_dependency_graph_edges DependencyGraphEdges "
    toDate(SnapshotAt) AS snapshot, System AS system, Name AS name, Version AS version,
    Requirement AS requirement,
    From.System AS from_system, From.Name AS from_name, From.Version AS from_version,
    To.System AS to_system, To.Name AS to_name, To.Version AS to_version" system

log "done: $(printf "%'d" "$(table_rows deps_dev_dependency_graph_edges)") edges, $(printf "%'d" "$(table_rows deps_dev_dependencies)") resolved dependencies"
