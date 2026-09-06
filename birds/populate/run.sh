#!/usr/bin/env bash
# runner: machine
# cpu: 32
# memory: 128G
# disk: 100G
# mode: once
# timeout: 96h
# Loads the eBird observations of one GBIF snapshot, plus the common names they are labelled with.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws
create_tables
birds_load_names
snap="${BIRDS_SNAPSHOT:-$(birds_latest_snapshot)}"
[ -n "$snap" ] || die "could not determine the latest GBIF snapshot"
log "loading eBird observations from the GBIF snapshot $snap"
birds_rebuild "$snap"
state_set snapshot "$snap"
log "done: $(table_rows birds) observations"
