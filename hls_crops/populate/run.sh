#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Loads the HLS multi-temporal crop chips - 3,854 satellite image cubes with a per-pixel crop
# label, both rasters in the row - from the Source Cooperative mirror, two-digit group at a time.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables

[ "$(table_rows hls_crops_classes)" = 14 ] || hls_crops_load_classes

groups="$(hls_crops_groups)"
[ -n "$groups" ] || die "the split files list no chips at all"
for g in $groups; do
    [ "$(hls_crops_rows "$g")" != 0 ] && continue
    hls_crops_load_group "$g" || warn "group $g: not loaded"
done
log "done: $(table_rows hls_crops) chips, $(ch_query "SELECT formatReadableSize(sum(length(image) + length(mask))) FROM \`$DB\`.hls_crops") of imagery"
