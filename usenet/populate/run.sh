#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# disk: 40G
# The UTZOO archive: a 1.65 GB squashfs, 11 GB unpacked, 2.1 million articles. Needs the disk
# room for the unpack, and removes it again. Idempotent - both tables are replaced whole.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget python3 unsquashfs
create_tables
img="$WORK_DIR/utzoo.sqsh"
fetch "$USENET_URL" "$img"
usenet_load "$img"
rm -f "$img"
log "done: $(table_rows usenet_articles) articles"
