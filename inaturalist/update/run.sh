#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 7 * * 1
# timeout: 24h
# The export is refreshed monthly; rebuild when the file changes.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
v="$(inat_source_version)"
[ "$v" != "$(state_get version)" ] || { log "export unchanged ($v)"; exit 0; }
inat_rebuild; state_set version "$v"
