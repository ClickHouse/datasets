#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 50G
# mode: once
# timeout: 120h
# The flat half of Google's deps.dev export: 36.5 billion of its 36.9 billion rows.
#
# Smallest table first, so a schema or credential problem shows up in seconds rather than after
# an hour of the dependency graph. The two 8.5-billion-row tables and the 18.5-billion-row edge
# table are last.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
# Not pip_install: it derives the import name from the package name, and
# google-cloud-bigquery-storage imports as google.cloud.bigquery_storage, so it would reinstall
# on every run. Check what we actually import.
python3 -c 'import google.cloud.bigquery_storage, pyarrow' 2>/dev/null \
    || pip3 install -q --break-system-packages google-cloud-bigquery-storage pyarrow \
    || pip3 install -q google-cloud-bigquery-storage pyarrow
python3 -c 'import google.cloud.bigquery_storage, pyarrow' \
    || die "the BigQuery Storage Read API client could not be installed"
create_tables
mkdir -p "$WORK_DIR"

require_config BQ_BILLING_PROJECT
export BQ_BILLING_PROJECT
[ -r "$DEPS_DEV_KEY_FILE" ] || die "cannot read the service account key at $DEPS_DEV_KEY_FILE"

log "deps.dev snapshot: $(deps_dev_snapshot)"

deps_dev_load deps_dev_projects Projects \
  'SnapshotAt=snapshot,Type=type,Name=name,OpenIssuesCount=open_issues_count,StarsCount=stars_count,ForksCount=forks_count,Licenses=licenses,Description=description,Homepage=homepage,OSSFuzz.LineCount=ossfuzz_line_count,OSSFuzz.LineCoverCount=ossfuzz_line_cover_count,OSSFuzz.Date=ossfuzz_date,OSSFuzz.ConfigURL=ossfuzz_config_url' \
  none

deps_dev_load deps_dev_package_version_to_project PackageVersionToProject \
  'SnapshotAt=snapshot,System=system,Name=name,Version=version,ProjectType=project_type,ProjectName=project_name,RelationProvenance=relation_provenance,RelationType=relation_type' \
  system

deps_dev_load deps_dev_package_version_hashes PackageVersionHashes \
  'SnapshotAt=snapshot,Hash=hash,HashType=hash_type,System=system,Name=name,Version=version' \
  none

deps_dev_load deps_dev_dependencies Dependencies \
  'SnapshotAt=snapshot,System=system,Name=name,Version=version,Dependency.System=dep_system,Dependency.Name=dep_name,Dependency.Version=dep_version,MinimumDepth=minimum_depth' \
  system

deps_dev_load deps_dev_dependents Dependents \
  'SnapshotAt=snapshot,System=system,Name=name,Version=version,Dependent.System=dependent_system,Dependent.Name=dependent_name,Dependent.Version=dependent_version,MinimumDepth=minimum_depth,DependentIsHighestReleaseWithResolution=dependent_is_highest_release_with_resolution' \
  system

deps_dev_load deps_dev_dependency_graph_edges DependencyGraphEdges \
  'SnapshotAt=snapshot,System=system,Name=name,Version=version,Requirement=requirement,From.System=from_system,From.Name=from_name,From.Version=from_version,To.System=to_system,To.Name=to_name,To.Version=to_version' \
  system

log "done: $(printf "%'d" "$(table_rows deps_dev_dependency_graph_edges)") edges, $(printf "%'d" "$(table_rows deps_dev_dependencies)") resolved dependencies"
