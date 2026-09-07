#!/usr/bin/env bash
# runner: machine
# cpu: 8
# memory: 32G
# disk: 100G
# mode: once
# timeout: 96h
# Loads every published data package, one package at a time, resuming from what is already there.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
mapfile -t studies < <(movebank_index | cut -f1 | sort -u)
log "${#studies[@]} packages to consider"
batch=(); n=0
for id in "${studies[@]}"; do
    [ "$(ch_query "SELECT count() = 0 FROM \`$DB\`.movebank_events WHERE study_id = '$id'")" = 1 ] || continue
    batch+=("$id")
    if [ ${#batch[@]} -ge "${MOVEBANK_BATCH:-20}" ]; then
        s="$(create_staging movebank_events)"
        for b in "${batch[@]}"; do movebank_load_study "$s" "$b"; done
        append_from_staging movebank_events "$s"
        n=$((n + ${#batch[@]})); batch=()
        log "$n packages loaded, $(table_rows movebank_events) events"
    fi
done
if [ ${#batch[@]} -gt 0 ]; then
    s="$(create_staging movebank_events)"
    for b in "${batch[@]}"; do movebank_load_study "$s" "$b"; done
    append_from_staging movebank_events "$s"
fi
movebank_load_studies
log "done: $(table_rows movebank_events) events from $(table_rows movebank_studies) packages"
