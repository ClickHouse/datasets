#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 10G
# mode: cron
# schedule: 0 5 * * 2
# timeout: 48h
# deps.dev publishes a snapshot every Monday, and every one of them is a complete restatement of
# the whole graph rather than a delta - a version resolved differently this week changes rows that
# were written years ago. So an update is the same six full-replace loads the first load ran, and
# the only question this script answers is whether there is a new snapshot to run them for.
#
# Tuesday rather than Monday: the Monday snapshot is written during Monday, and a run that starts
# while it is being written reads a partition that is still growing. The row count then disagrees
# with INFORMATION_SCHEMA and the load dies on the completeness check - correctly, but a day late
# is cheaper than a failure a week.
#
# Readers see the previous snapshot throughout. Each table is swapped in by replace_from_staging
# only once its own count matches BigQuery's, so a run that dies halfway leaves the collection on
# a mixture of this week and last for the tables it had already swapped. That is the one way the
# six can disagree, and the monitor checks for it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
mkdir -p "$WORK_DIR"

require_config BQ_BILLING_PROJECT
export BQ_BILLING_PROJECT
# The same preflight populate runs. Without the setting every read falls back to `tabledata.list`
# at 16,700 rows/s, which would not finish this in a week, and nothing in the output would say so.
[ "$(ch_query "SELECT count() FROM system.settings WHERE name = 'bigquery_use_storage_read_api'")" = 1 ] \
    || die "this server has no bigquery_use_storage_read_api (ClickHouse#137565); it is $(ch_query 'SELECT version()')"

latest="$(deps_dev_snapshot)"
have="$(deps_dev_loaded_snapshot)"
log "deps.dev publishes $latest; we hold ${have:-nothing}"

# Not `-ge`: a pinned load in progress keeps deps_dev_snapshot on an older date than the tables
# would have if that load had finished, and re-running it is exactly right. Equality is the only
# case with nothing to do.
if [ -n "$have" ] && [ "$have" = "$latest" ]; then
    log "nothing to do: $latest is already loaded"
    exit 0
fi

deps_dev_load_all

log "done: $latest, $(printf "%'d" "$(table_rows deps_dev_dependency_graph_edges)") edges, $(printf "%'d" "$(table_rows deps_dev_dependencies)") resolved dependencies"
