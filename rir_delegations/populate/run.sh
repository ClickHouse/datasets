#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Every daily file the five registries have published, a registry-month at a time. About 40,000
# files and ~11 billion rows; safe to interrupt, the ledger remembers months.
#
#   RIR_JOBS=6                      months in flight (default 6)
#   RIR_REGISTRIES="ripencc arin"   only these
#
# A month rather than a day: a day is ~260,000 rows and 40,000 inserts of that size would spend
# all their time on round trips rather than on data. A month is thirty small files fetched
# together and one insert, and it is still small enough to redo after an interruption.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    rir_load_unit "$2" "$3"
    exit $?
fi

ensure_prereqs clickhouse curl
create_tables

# How many days of each month the ledger already has. A month is enqueued when the index knows
# of more days than the ledger has loaded - which is how the current month comes back every day
# without the finished months being touched at all.
done_f="$WORK_DIR/loaded-days.txt"
ch_query "SELECT registry || ' ' || formatDateTime(month, '%Y%m') || ' ' || toString(length(days))
          FROM \`$DB\`.rir_delegation_files FINAL" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"

units=()
for r in $RIR_REGISTRIES; do
    n=0
    idx="$(rir_index "$r")" || die "$r: could not list the archive"
    while read -r ym available; do
        [ -n "$ym" ] || continue
        loaded="$(awk -v k="$r $ym " '$0 ~ "^" k {print $3}' "$done_f")"
        [ "${loaded:-0}" -ge "$available" ] && continue
        units+=("$r $ym"); n=$((n + 1))
    done < <(cut -f1 "$idx" | cut -c1-6 | sort | uniq -c | awk '{print $2, $1}')
    log "$r: $n month(s) with days still to load"
done
[ ${#units[@]} -gt 0 ] || { log "every month is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "${#units[@]} registry-month(s) to load, $RIR_JOBS at a time"
printf '%s\n' "${units[@]}" | xargs -P "$RIR_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows rir_delegations) rows"
