#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Every LODES file: 2002 to 2023, 52 states, three series. About 4,600 gzips, 45 GB down, three
# billion rows up. Days, not hours - and safe to interrupt, because the ledger records a file when
# it is in and the next run takes the rest.
#
#   LODES_JOBS=4           files in flight (default 4)
#   LODES_ONLY=rac,wac     only these series
#   LODES_STATE=ri,ma      only these states
#   LODES_FROM_YEAR=2015   start here instead of 2002
#   LODES_REDO=1           ignore the ledger
#
# The crosswalk is loaded first and whole, because every other table is keyed on a block code and
# unusable without it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    lodes_load "$2" "$3" "$4" "$5"
    exit $?
fi

ensure_prereqs clickhouse curl wget gzip python3
create_tables

if [ "$(table_rows lodes_xwalk 2>/dev/null || echo 0)" -lt 8000000 ]; then
    lodes_load_xwalk
fi

done_f="$WORK_DIR/loaded.txt"
ch_query "SELECT dataset || ' ' || state || ' ' || part || ' ' || toString(year)
          FROM \`$DB\`.lodes_files FINAL" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"
[ "${LODES_REDO:-0}" = 1 ] && : > "$done_f"

units="$WORK_DIR/units.txt"; : > "$units"
mapfile -t states < <(if [ -n "${LODES_STATE:-}" ]; then tr ',' '\n' <<<"$LODES_STATE"; else lodes_states; fi)
[ ${#states[@]} -gt 0 ] || die "no states to load"
log "${#states[@]} state(s)"

for ds in $(tr ',' ' ' <<<"${LODES_ONLY:-od rac wac}"); do
    for st in "${states[@]}"; do
        [ -n "$st" ] || continue
        years="$(lodes_years "$st" "$ds" || true)"
        [ -n "$years" ] || { log "$ds/$st: the server lists nothing"; continue; }
        for y in $years; do
            [ "$y" -ge "${LODES_FROM_YEAR:-2002}" ] || continue
            # Four fields, always. xargs -L1 splits on whitespace and collapses runs of it, so
            # an empty `part` cannot be written as two spaces - it has to be a placeholder, and
            # lodes_load turns '-' back into ''.
            if [ "$ds" = od ]; then
                for part in main aux; do
                    grep -qx "$ds $st $part $y" "$done_f" && continue
                    printf '%s %s %s %s\n' "$ds" "$st" "$part" "$y" >> "$units"
                done
            else
                grep -qx "$ds $st  $y" "$done_f" && continue
                printf '%s %s - %s\n' "$ds" "$st" "$y" >> "$units"
            fi
        done
    done
done

n="$(wc -l < "$units")"
[ "$n" -gt 0 ] || { log "every published file is already loaded"; exit 0; }
log "$n file(s) to load, $LODES_JOBS at a time"

export DATASETS_NO_LOCK=1
xargs -P "$LODES_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit < "$units" || true

log "done: $(table_rows lodes_od) od rows, $(table_rows lodes_rac) rac, $(table_rows lodes_wac) wac"
