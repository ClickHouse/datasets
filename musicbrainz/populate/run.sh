#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# The whole export, 38 tables. MUSICBRAINZ_EXPORT pins a particular one; the default is the newest,
# and MUSICBRAINZ_TABLES='track work' restricts the run to the tables named.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget tar lbzip2
create_tables
export_id="${MUSICBRAINZ_EXPORT:-$(mb_latest)}"
[ -n "$export_id" ] || die "could not read $MB_BASE/LATEST"
log "loading export $export_id"
mb_load_export "$export_id"
state_set export_id "$export_id"
log "done: $(table_rows musicbrainz_artist) artists, $(table_rows musicbrainz_release) releases, $(table_rows musicbrainz_recording) recordings"
