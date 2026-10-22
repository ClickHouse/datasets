#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Loads the global one-arc-second elevation model, one latitude band at a time: 181 bands of 361
# tiles, 65,341 tiles in all, 189 GiB of gzipped .hgt in and 2,352,276 rows of 600x600 heights out.
#
# RESUMES BY BAND. elevation_files records every tile loaded, so a band whose tile count already
# matches the mirror is skipped; a band that failed half way has fewer and is redone whole, which
# is safe because the insert that failed was undone by name.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables

bands="$(elev_bands)"
[ -n "$bands" ] || die "the mirror lists no latitude bands"
log "$(printf '%s\n' "$bands" | wc -l) bands to consider"
for b in $bands; do
    want="$(elev_band_tiles "$b")"
    have="$(elev_band_loaded "$b")"
    [ "${have:-0}" = "${want:-0}" ] && { log "band $b: already loaded ($have tiles)"; continue; }
    elev_load_band "$b" || warn "band $b: not loaded"
done
log "done: $(table_rows elevation_tiles) squares from $(table_rows elevation_files) tiles"
