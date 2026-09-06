#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 50G
# mode: cron
# schedule: 0 3 10 * *
# timeout: 240h
# Every snapshot is a full rebuild of the history since 2001, because an edit made today can change
# events from ten years ago (a revert, a page move, a user rename). Upstream says so explicitly and
# warns that downloading only the new files produces inconsistent data, so this reloads the whole
# snapshot into a staging table and swaps it in when it is complete. Readers keep seeing the previous
# snapshot until then. It runs on the 10th because snapshots are published in the first week.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
snap="${MWH_SNAPSHOT:-$(mwh_latest_snapshot)}"
[ -n "$snap" ] || die "could not determine the latest snapshot from $MWH_BASE"
current="$(ch_query "SELECT max(snapshot) FROM \`$DB\`.mediawiki_history_files")"
if [ "$snap" = "$current" ] && [ "${MWH_FORCE:-0}" != 1 ]; then
    log "snapshot $snap is already loaded"; exit 0
fi
log "rebuilding from snapshot $snap (currently ${current:-none})"
mwh_load "$snap"
log "done: $(table_rows mediawiki_history) events from snapshot $snap"
