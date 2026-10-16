#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 100h
# Every published trace's analysis page, a samplepoint-month at a time. ~50,000 small pages across
# seven samplepoints and twenty-seven years.
#
#   MAWI_JOBS=3                   months in flight; kept low, this is a university server
#   MAWI_SAMPLEPOINTS="F"         only these
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    mawi_load_unit "$2" "$3"
    exit $?
fi

ensure_prereqs clickhouse curl python3
create_tables

done_f="$WORK_DIR/done.txt"
ch_query "SELECT samplepoint || ' ' || month || ' ' || toString(traces) FROM \`$DB\`.mawi_files FINAL" \
    2>/dev/null | sort -u > "$done_f" || : > "$done_f"

units=()
for sp in $MAWI_SAMPLEPOINTS; do
    n=0
    while read -r ym available; do
        [ -n "$ym" ] || continue
        loaded="$(awk -v k="$sp $ym " '$0 ~ "^" k {print $3}' "$done_f")"
        # A month is done when it holds every trace the year page lists. Only the current month is
        # ever short, which is what brings it back tomorrow.
        [ "${loaded:-0}" -ge "$available" ] && continue
        units+=("$sp $ym"); n=$((n + 1))
    done < <(mawi_months "$sp")
    log "samplepoint-$sp: $n month(s) to load"
done
[ ${#units[@]} -gt 0 ] || { log "every month is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "${#units[@]} samplepoint-month(s) to load, $MAWI_JOBS at a time"
printf '%s\n' "${units[@]}" | xargs -P "$MAWI_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows mawi_traces) traces, $(table_rows mawi_protocols) protocol rows"
