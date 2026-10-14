#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 720h
# All 107 months of CrUX, newest first. 2.19 billion rows, ~23 TB over the wire, ~78 hours of
# BigQuery REST reads single-threaded. Safe to interrupt: crux_months remembers what landed.
#
#   CRUX_JOBS=4           months to read at once (default 4)
#   CRUX_ORDER=asc        oldest first instead
#   CRUX_MONTHS=12        stop after this many months
#   CRUX_ONLY=202608,...  only these months
#
# This dataset costs money to load. BigQuery charges nothing for tabledata.list itself, but the
# bytes leave Google's network and egress is billed to the service account's project. Check the
# billing console after the first month rather than after the hundredth.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    crux_load_month "$2"
    exit $?
fi

require_config BQ_SA_KEY_FILE BQ_BILLING_PROJECT GCS_STAGING_BUCKET
ensure_prereqs clickhouse python3
create_tables

mapfile -t want < <(crux_all_months)
[ -z "${CRUX_ONLY:-}" ] || mapfile -t want < <(tr ',' '\n' <<<"$CRUX_ONLY")
mapfile -t done_months < <(crux_loaded_months)
todo=()
for m in "${want[@]}"; do
    printf '%s\n' "${done_months[@]}" | grep -qx "$m" || todo+=("$m")
done
[ -z "${CRUX_MONTHS:-}" ] || todo=("${todo[@]:0:$CRUX_MONTHS}")
[ ${#todo[@]} -gt 0 ] || { log "every month is already loaded"; exit 0; }

# Four at once, not thirty-two. Each month is one REST pagination stream, so concurrency buys
# throughput right up until it buys BigQuery rate limiting instead - and every stream is also an
# INSERT into the same table, which is where the parts come from.
jobs="${CRUX_JOBS:-$CRUX_JOBS_DEFAULT}"
# The workers inherit this write lock's descriptor; flock follows the descriptor, so a worker that
# tried to take it again would find it held by its own parent. They are told not to lock at all.
export DATASETS_NO_LOCK=1
log "${#todo[@]} months to load, $jobs at a time (${todo[0]} first)"
printf '%s\n' "${todo[@]}" | xargs -P "$jobs" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows crux_origins) rows across $(ch_query "SELECT count() FROM \`$DB\`.crux_months FINAL") months"
