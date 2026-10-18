#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 50 4 * * 3
# timeout: 6h
# Weekly, and the same work as populate every time.
#
# GeoNames rebuilds the dump daily and also publishes daily modification and deletion files.
# The deltas are not used: applying a deletion needs a mutation, which a plain_rewritable disk
# does not support, so a table built from deltas would accumulate every place ever registered
# and silently drift from the source. A full replace costs a few minutes and cannot drift.
#
# Weekly rather than daily because a global gazetteer does not change fast enough to justify
# rewriting 33 million rows every morning, and because the swap is the expensive part.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip
create_tables
dir="$WORK_DIR/dump"
rm -rf "$dir"
geonames_fetch "$dir"
geonames_load "$dir"
rm -rf "$dir"
log "done: $(table_rows geonames) places, $(table_rows geonames_alternate_names) alternate names"
