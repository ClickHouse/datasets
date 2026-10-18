#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 5 8 * *
# timeout: 4h
# Monthly, and a no-op except four times a year.
#
# ONS publishes in February, May, August and November, and a release is a complete restatement
# rather than an increment - postcodes are added, terminated and re-coded against new boundary
# vintages all at once. So the only question is whether the newest release is the one already
# loaded, and if it is not, the answer is to reload: the same work populate does.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip python3
create_tables

read -r item title <<<"$(onspd_latest)" || die "could not find the current ONSPD release"
release="$(sed -E 's/.*\(([A-Za-z]+) ([0-9]{4})\).*/\1_\2/' <<<"$title" | tr 'a-z' 'A-Z')"
have="$(ch_query "SELECT any(\`release\`) FROM \`$DB\`.uk_postcodes" 2>/dev/null)"
if [ -n "$have" ] && [ "$have" = "$release" ]; then
    log "release $release is already loaded"
    exit 0
fi
log "new release $release (loaded: ${have:-none}); reloading"

zip="$WORK_DIR/onspd.zip"
dir="$WORK_DIR/onspd"
rm -f "$zip"
fetch "$ONSPD_ITEM_DATA/$item/data" "$zip"
rm -rf "$dir"; mkdir -p "$dir"
unzip -o -q -j "$zip" 'Data/ONSPD_*_UK.csv' -d "$dir" || die "could not unpack the release"
csv="$(ls "$dir"/ONSPD_*_UK.csv 2>/dev/null | head -1)"
[ -n "$csv" ] || die "the zip did not contain a whole-UK CSV"
onspd_load "$csv" "$release"
rm -rf "$dir" "$zip"
log "done: $(table_rows uk_postcodes) postcodes, release $release"
