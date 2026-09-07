#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 100G
# mode: once
# timeout: 240h
# Loads the historical archive a year at a time, resuming from what is already in the table.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
export NDBC_HIST NDBC_CONVERT="$DATASET_DIR/populate/ndbc_convert.py"
ndbc_load_stations
for y in $(ndbc_file_list | awk '{print $2}' | sort -u); do
    if [ "$(ch_query "SELECT count() > 0 FROM \`$DB\`.ndbc_observations WHERE toYear(time) = $y")" = 1 ]; then
        continue
    fi
    s="$(create_staging ndbc_observations)"
    ndbc_load_year "$s" "$y"
    append_from_staging ndbc_observations "$s"
    log "$y: $(table_rows ndbc_observations) observations in total"
done
log "done: $(table_rows ndbc_observations) observations from $(ch_query "SELECT uniqExact(station) FROM \`$DB\`.ndbc_observations") stations"
