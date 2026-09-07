#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# The newest monthly dump. DISCOGS_DUMP=20260901 pins a particular one, and
# DISCOGS_PARTS_WANTED='releases' restricts the run to the parts named.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 gzip
create_tables
dump="${DISCOGS_DUMP:-$(discogs_latest)}"
[ -n "$dump" ] || die "could not find a dump in the index at $DISCOGS_INDEX"
log "loading dump $dump"
discogs_load "$dump"
state_set dump "$dump"
log "done: $(table_rows discogs_releases) releases, $(table_rows discogs_tracks) tracks, $(table_rows discogs_artists) artists"
