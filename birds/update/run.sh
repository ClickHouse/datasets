#!/usr/bin/env bash
# runner: machine
# cpu: 32
# memory: 128G
# disk: 100G
# mode: cron
# schedule: 0 5 15 * *
# timeout: 96h
# GBIF publishes a new snapshot every month and each one supersedes the last, so this rebuilds rather
# than appends. Nothing to do while the snapshot on the bucket is the one already loaded.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws
create_tables
snap="$(birds_latest_snapshot)"
[ -n "$snap" ] || die "could not determine the latest GBIF snapshot"
if [ "$snap" = "$(state_get snapshot)" ] && [ "${BIRDS_FORCE:-0}" != 1 ]; then
    log "snapshot $snap is already loaded"; exit 0
fi
birds_load_names
log "rebuilding from the GBIF snapshot $snap"
birds_rebuild "$snap"
state_set snapshot "$snap"
log "done: $(table_rows birds) observations"
