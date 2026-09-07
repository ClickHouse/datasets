#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 6 * * 4
# timeout: 24h
# MusicBrainz publishes a full export twice a week and hourly replication packets in between. The
# packets are the cheap way to stay current, but applying them means replaying PostgreSQL statements
# against a live schema, which is not what these tables are; a weekly full reload costs bandwidth and
# gets the same answer. Each table goes through staging, so readers see the old data until the new
# table is complete.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget tar lbzip2
create_tables
export_id="$(mb_latest)"
[ -n "$export_id" ] || die "could not read $MB_BASE/LATEST"
if [ "$(state_get export_id)" = "$export_id" ]; then log "export $export_id already loaded"; exit 0; fi
log "new export: $export_id (have: $(state_get export_id none))"
mb_load_export "$export_id"
state_set export_id "$export_id"
log "done: $(table_rows musicbrainz_artist) artists, $(table_rows musicbrainz_release) releases, $(table_rows musicbrainz_recording) recordings"
