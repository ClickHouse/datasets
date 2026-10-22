#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 8h
# Loads the HLS cloud-gap-imputation set - 7,851 cloud-free 18-band chips with their acquisition
# dates, a masked copy of each validation chip, and 20,048 real cloud shapes to paste over them.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables

# The cloud masks first: 1 GB against the chips' 16 GB, so a broken run is found in minutes
# rather than in an hour.
for g in $(hls_gapfill_cloud_groups); do
    [ "$(hls_gapfill_cloud_rows "$g")" != 0 ] && continue
    hls_gapfill_load clouds "$g" || warn "cloud group $g: not loaded"
done
for g in $(hls_gapfill_chip_groups); do
    [ "$(hls_gapfill_chip_rows "$g")" != 0 ] && continue
    hls_gapfill_load chips "$g" || warn "chip group $g: not loaded"
done
log "done: $(table_rows hls_gapfill_chips) chips and $(table_rows hls_gapfill_cloud_masks) cloud masks"
