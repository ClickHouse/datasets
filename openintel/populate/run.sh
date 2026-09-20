#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 1440h
# All of OpenINTEL's open access data: ~25 TB of Parquet and JSON, read straight out of their object
# storage into the tables, one month of one measurement at a time. It is safe to interrupt and
# rerun - openintel_loads remembers what landed - and it is deliberately unhurried, because their
# terms ask that downloads not put undue load on the project's servers.
#
#   OPENINTEL_JOBS=3        months to load at once (default 3; be kind, this is a university's server)
#   OPENINTEL_UNITS=20      stop after this many units
#   OPENINTEL_RECENT=1      only this month and last - what update/run.sh uses
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# One unit, run by the parent through xargs.
if [ "${1:-}" = "--unit" ]; then
    case "$2" in
        fdns)     oi_load_fdns "$3" "$4" "$5" ;;
        fdns_day) oi_load_fdns_day "$3" "$4" "$5" ;;
        rir)      oi_load_rir "$3" "$4" "$5" ;;
        ptl)      oi_load_ptl "$3" "$4" ;;
        cctld)    oi_load_cctld "$3" "$4" "$5" ;;
        *) die "unknown unit kind: $2" ;;
    esac
    exit $?
fi

ensure_prereqs clickhouse curl python3
create_tables

jobs="${OPENINTEL_JOBS:-3}"
plan="$WORK_DIR/plan.tsv"
oi_plan > "$plan" || die "could not work out what is left to load"
[ -z "${OPENINTEL_UNITS:-}" ] || { head -n "$OPENINTEL_UNITS" "$plan" > "$plan.cut"; mv "$plan.cut" "$plan"; }

total="$(wc -l < "$plan")"
[ "$total" -gt 0 ] || { log "nothing left to load"; exit 0; }
log "$total units to load, $jobs at a time"

# A unit that fails is not recorded, so the next pass picks it up again rather than the run dying.
export DATASETS_NO_LOCK=1
failed=0
xargs -P "$jobs" -L1 "$SCRIPT_PATH" --unit < "$plan" || failed=1

log "done this pass: $(ch_query "SELECT formatReadableSize(sum(bytes)) FROM \`$DB\`.openintel_loads FINAL") read, $(ch_query "SELECT formatReadableQuantity(sum(rows)) FROM \`$DB\`.openintel_loads FINAL") rows in total"
[ "$failed" = 0 ] || log "some units failed; rerun to retry them"
