#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 120h
# Every daily ROA dump the archive holds, a TAL-month at a time. roas.csv begins in March 2015;
# eleven trust anchors, about 1.2 billion rows. Safe to interrupt - the ledger names the days.
#
#   RPKI_JOBS=6          months in flight (default 6)
#   RPKI_TALS="ripencc"  only these trust anchors
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    rpki_load_unit "$2" "$3"
    exit $?
fi

ensure_prereqs clickhouse curl
create_tables

# A month is enqueued when the archive has days the ledger does not. Day listings for finished
# months are cached permanently, so this is cheap after the first run.
done_f="$WORK_DIR/loaded-days.txt"
ch_query "SELECT tal || ' ' || formatDateTime(month, '%Y%m') || ' ' || toString(length(days))
          FROM \`$DB\`.rpki_files FINAL" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"

units=()
for t in $RPKI_TALS; do
    n=0
    while IFS= read -r ym; do
        [ -n "$ym" ] || continue
        available="$(rpki_days "$t" "$ym" | grep -c . || true)"
        [ "${available:-0}" -gt 0 ] || continue
        loaded="$(awk -v k="$t $ym " '$0 ~ "^" k {print $3}' "$done_f")"
        [ "${loaded:-0}" -ge "$available" ] && continue
        units+=("$t $ym"); n=$((n + 1))
    done < <(rpki_months "$t")
    log "$t: $n month(s) with days still to load"
done
[ ${#units[@]} -gt 0 ] || { log "every month is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "${#units[@]} TAL-month(s) to load, $RPKI_JOBS at a time"
printf '%s\n' "${units[@]}" | xargs -P "$RPKI_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows rpki_roas) rows"
