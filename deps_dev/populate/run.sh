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
# The load itself is deps_dev_load_all in lib.sh, shared with update: every table holds exactly
# one snapshot and every load is a full replace, so the first load and a weekly catch-up are the
# same six statements. What is only here is the preflight below, which is worth failing on before
# a 36-billion-row read rather than during one.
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

deps_dev_load_all

log "done: $(printf "%'d" "$(table_rows deps_dev_dependency_graph_edges)") edges, $(printf "%'d" "$(table_rows deps_dev_dependencies)") resolved dependencies"
