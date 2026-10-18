#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4h
# The current ONS Postcode Directory: 254 MB zip, 1.5 GB CSV, 2.73 million postcodes.
# Idempotent - the table is replaced whole.
#
#   ONSPD_ITEM=<arcgis item id>   load a specific release instead of the newest
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip python3
create_tables

if [ -n "${ONSPD_ITEM:-}" ]; then
    item="$ONSPD_ITEM"; title="item $ONSPD_ITEM"
else
    read -r item title <<<"$(onspd_latest)" || die "could not find the current ONSPD release"
fi
# 'ONS Postcode Directory (August 2026)' -> 'AUG_2026', which is also how ONS names the CSV.
release="$(sed -E 's/.*\(([A-Za-z]+) ([0-9]{4})\).*/\1_\2/' <<<"$title" | tr 'a-z' 'A-Z')"
[ -n "$release" ] || release="$item"
log "newest release: $title (item $item)"

zip="$WORK_DIR/onspd.zip"
dir="$WORK_DIR/onspd"
fetch "$ONSPD_ITEM_DATA/$item/data" "$zip"
rm -rf "$dir"; mkdir -p "$dir"
# Only the single whole-UK CSV; the zip also carries a per-prefix split of the same rows and a
# documentation folder, and unpacking all of it is 4 GB for no reason.
unzip -o -q -j "$zip" 'Data/ONSPD_*_UK.csv' -d "$dir" || die "could not unpack the release"
csv="$(ls "$dir"/ONSPD_*_UK.csv 2>/dev/null | head -1)"
[ -n "$csv" ] || die "the zip did not contain a whole-UK CSV"

onspd_load "$csv" "$release"
rm -rf "$dir" "$zip"
log "done: $(table_rows uk_postcodes) postcodes"
