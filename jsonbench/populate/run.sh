#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Loads the files in batches and records how far it got, so an interrupted run resumes at the batch
# boundary rather than starting again. JSONBENCH_FILES loads fewer than the full billion - the
# benchmark itself publishes 1m/10m/100m/1000m variants, which are simply the first N files.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
target="${JSONBENCH_FILES:-$JSONBENCH_TOTAL_FILES}"
batch="${JSONBENCH_BATCH:-25}"
loaded="$(state_get files_loaded 0)"
[ "$loaded" -lt "$target" ] || { log "already loaded $loaded of $target files"; exit 0; }
log "loading files $((loaded + 1))..$target of $JSONBENCH_TOTAL_FILES ($batch at a time)"
while [ "$loaded" -lt "$target" ]; do
    from=$((loaded + 1))
    to=$((loaded + batch))
    [ "$to" -le "$target" ] || to="$target"
    jsonbench_load jsonbench "$from" "$to"
    loaded="$to"
    state_set files_loaded "$loaded"
    log "$loaded/$target files, $(table_rows jsonbench) events"
done
log "done: $(table_rows jsonbench) events"
