#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 7 3 * *
# timeout: 24h
# Discogs publishes on the first of the month; this looks on the third, so a dump that lands late is
# still there. There is no incremental form - the dump is a full snapshot - so each table is rebuilt
# through staging and the previous data stays readable until the new one is complete.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 gzip
create_tables
dump="$(discogs_latest)"
[ -n "$dump" ] || die "could not find a dump in the index at $DISCOGS_INDEX"
if [ "$(state_get dump)" = "$dump" ]; then log "dump $dump already loaded"; exit 0; fi
log "new dump: $dump (have: $(state_get dump none))"
discogs_load "$dump"
state_set dump "$dump"
log "done: $(table_rows discogs_releases) releases, $(table_rows discogs_tracks) tracks"
