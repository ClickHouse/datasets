#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 720h
# All 107 months of CrUX, newest first. 2.19 billion rows. Safe to interrupt: crux_months
# remembers what landed, and a month that fails drops its staging table on the way out.
#
#   CRUX_JOBS=3           months to read at once (default 3)
#   CRUX_ORDER=asc        oldest first instead
#   CRUX_MONTHS=12        stop after this many months
#   CRUX_ONLY=202608,...  only these months
#
# This dataset costs money to load, and the number worth knowing is the egress. Each month is
# exported to GCS as Parquet by `bq extract`, which runs server-side and is free, and ClickHouse
# then reads that back out of the bucket: 61 GB for 202509, so roughly 6.5 TB for the full
# history. (Reading through the bigquery() table function instead would be 23 TB and three
# thousand years - see lib.sh.) BigQuery charges nothing for the extract and nothing for storing
# a few hours of staged Parquet, so what lands on the bill is the bytes leaving Google's network.
# Measured 2026-10-16: a month is about half an hour of reading at max_threads 2, so three at a
# time finishes the history in roughly eighteen hours.
#
# Check the billing console after the first month rather than after the hundredth.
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
# A set lookup, not `printf ... | grep -qx`. Under `set -o pipefail` that pipeline is a trap:
# grep -q exits on the first match, printf is killed by SIGPIPE as soon as the list is bigger
# than the 64 KB pipe buffer, and the pipeline's status becomes 141 - so the test reads as
# false exactly when it is true, and only once the list grows past a page. rum_archive had
# 3,682 entries and therefore re-loaded its entire five-year history every night since
# 2026-10-12, twelve times over, 22.5 billion rows where 2.1 billion was the answer.
declare -A have_month=()
for k in ${done_months[@]+"${done_months[@]}"}; do have_month["$k"]=1; done
todo=()
for m in "${want[@]}"; do
    [ -n "${have_month["$m"]:-}" ] || todo+=("$m")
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
