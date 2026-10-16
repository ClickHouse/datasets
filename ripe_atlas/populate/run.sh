#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 200h
# The bulk-published parts of RIPE Atlas: the probe inventory from 2014, the measurement catalogue
# from 2015, the anchor mesh from 2025, and the probe connection events for as long as RIPE keeps
# them. Measurement results are not loaded - see the README.
#
#   ATLAS_JOBS=4                 files in flight; kept low on purpose, this is a community service
#   ATLAS_KINDS="probes"         only these kinds
#
# Connections first, because they are the only kind with a retention limit: every hour not
# captured before it ages out is gone for good, while the FTP archives will still be there
# tomorrow.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    atlas_load_unit "$2" "$3"
    exit $?
fi

ensure_prereqs clickhouse curl
create_tables

done_f="$WORK_DIR/done.txt"
ch_query "SELECT kind || ' ' || stem FROM \`$DB\`.atlas_files FINAL" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"

units=()
for kind in $ATLAS_KINDS; do
    n=0
    while IFS= read -r stem; do
        [ -n "$stem" ] || continue
        grep -qx "$kind $stem" "$done_f" && continue
        # Today's files are not complete until it is over.
        [ "$stem" = "$(date -u +%Y%m%d)" ] && continue
        units+=("$kind $stem"); n=$((n + 1))
    done < <(atlas_units "$kind")
    log "$kind: $n day(s) to load"
done
[ ${#units[@]} -gt 0 ] || { log "every day is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "${#units[@]} day(s) to load, $ATLAS_JOBS at a time"
printf '%s\n' "${units[@]}" | xargs -P "$ATLAS_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows atlas_probes) probe rows, $(table_rows atlas_measurements) measurement rows"
