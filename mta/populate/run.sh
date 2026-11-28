#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 96h
# Every MTA dataset of this collection: ~3.3 billion rows from data.ny.gov, a month of one dataset at
# a time, and the 680 weekly turnstile files of 2010-2023 from web.mta.info. Safe to interrupt; the
# ledger (mta_units) remembers months, and a re-run asks data.ny.gov again only about datasets whose
# rowsUpdatedAt has moved.
#
#   MTA_JOBS=4                          units in flight (default 4); data.ny.gov serves ~2.4 MB/s each
#   MTA_ONLY="mta_bus_stops ..."        just these tables (mta_subway_turnstiles for the turnstiles)
#   MTA_RECOUNT=1                       count every dataset at the source even if it has not moved
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

case "${1:-}" in
    --plan)
        # --plan <dir> <table> <id>: one dataset's units, into <dir>/<table>.<id>
        mta_plan_source "$3" "$4" > "$2/.$3.$4" && mv "$2/.$3.$4" "$2/$3.$4"
        exit $? ;;
    --unit)
        shift
        case "$1" in
            socrata)   mta_load_unit "$2" "$3" "$4" "$5" "$6" ;;
            turnstile) mta_turnstile_load "$2" "$3" "$4" ;;
            *) die "unknown unit kind: $1" ;;
        esac
        exit $? ;;
esac

ensure_prereqs clickhouse curl python3
create_tables

units="$WORK_DIR/units"
: > "$units"
rm -rf "$WORK_DIR/surveys"
socrata_tables="$(for t in ${MTA_ONLY:-$(mta_tables)}; do [ "$t" = mta_subway_turnstiles ] || echo "$t"; done)"
if [ -n "$socrata_tables" ]; then
    MTA_ONLY="$(echo $socrata_tables)" mta_plan "$units.socrata"
    # Biggest first, so the long months are not the tail of the run.
    sort -k5,5nr "$units.socrata" >> "$units"
    rm -f "$units.socrata"
fi
if [ -z "${MTA_ONLY:-}" ] || grep -qw mta_subway_turnstiles <<<"$MTA_ONLY"; then
    mta_turnstile_plan "$units.turnstile"
    cat "$units.turnstile" >> "$units"
    rm -f "$units.turnstile"
fi

n="$(wc -l < "$units")"
if [ "$n" = 0 ]; then
    log "nothing to load: every dataset is as the ledger records it"
else
    log "$n unit(s) to load, $(awk '$1 == "socrata" {s += $5} END {print s + 0}' "$units") rows from data.ny.gov, $MTA_JOBS at a time"
    rc=0
    DATASETS_NO_LOCK=1 xargs -P "$MTA_JOBS" -L1 "$SCRIPT_PATH" --unit < "$units" || rc=$?
fi
# Also after a partial failure: the datasets that did load completely need not be counted again.
mta_record_sources
if [ "$n" != 0 ]; then
    [ "$rc" = 0 ] || die "some units failed (xargs exit $rc); the ledger holds the ones that loaded, re-run to retry the rest"
fi
log "done: $(ch_query "SELECT formatReadableQuantity(sum(rows)) FROM \`$DB\`.mta_units FINAL") rows in the ledger"
