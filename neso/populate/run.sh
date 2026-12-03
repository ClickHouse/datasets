#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Every year of GB demand since 2001, and the whole generation-mix file. Twenty-six small CSVs,
# about 50 MB in total, fetched one at a time - NESO's license reserves their right to throttle a
# client that degrades the service and there is nothing here worth hurrying.
#
#   NESO_ONLY=demand|mix      only this half
#   NESO_FROM_YEAR=2015       start here instead of 2001
#   NESO_REDO=1               ignore the ledger
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget python3
create_tables

if [ "${NESO_ONLY:-}" != mix ]; then
    done_f="$WORK_DIR/loaded.txt"
    ch_query "SELECT toString(year) FROM \`$DB\`.neso_loaded FINAL WHERE resource = 'demand'" 2>/dev/null \
        | sort -u > "$done_f" || : > "$done_f"
    [ "${NESO_REDO:-0}" = 1 ] && : > "$done_f"

    this_year="$(date -u +%Y)"
    for y in $(neso_years); do
        [ "$y" -ge "$NESO_FROM_YEAR" ] || continue
        # The current year is reloaded every time; it gains a day every day.
        [ "$y" -lt "$this_year" ] && grep -qx "$y" "$done_f" && continue
        neso_load_demand "$y" || warn "$y: skipped"
    done
fi

if [ "${NESO_ONLY:-}" != demand ]; then
    neso_load_mix
fi

log "done: $(table_rows neso_demand) demand rows, $(table_rows neso_generation_mix) generation rows"
