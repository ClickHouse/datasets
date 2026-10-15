#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 120h
# Every daily PeeringDB dump CAIDA has kept, 2016 to today: about 3,600 dumps of ~110 MB each,
# ~800 million rows across twelve entity tables. A day is the unit of work.
#
#   PEERINGDB_JOBS=4    dumps in flight (default 4; each one parses 110 MB of JSON in Python)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    peeringdb_load_unit "$2"
    exit $?
fi

ensure_prereqs clickhouse curl python3
create_tables

done_f="$WORK_DIR/done.txt"
ch_query "SELECT toString(snapshot_date) FROM \`$DB\`.peeringdb_files FINAL" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"

units=()
while IFS= read -r d; do
    [ -n "$d" ] || continue
    grep -qx "$d" "$done_f" && continue
    units+=("$d")
done < <(peeringdb_days)
[ ${#units[@]} -gt 0 ] || { log "every dump is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "${#units[@]} daily dump(s) to load, $PEERINGDB_JOBS at a time"
printf '%s\n' "${units[@]}" | xargs -P "$PEERINGDB_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows peeringdb_networks) networks, $(table_rows peeringdb_net_ixlans) exchange presences"
