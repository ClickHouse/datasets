#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Loads PLATEAU - 29 million Japanese buildings and their attributes - from FLATEAU v2 on Source
# Cooperative: downloads all ~2,100 Parquet files (about 12 GiB), loads the six tables into staging,
# checks every count against the manifest and swaps them in together.
#
# Skips the work when the manifest is the one already loaded and the tables are not empty.
# PLATEAU_FORCE=1 reloads anyway. The download is kept until a load succeeds, so a failed run
# that is started again does not fetch the files twice.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

dir="$WORK_DIR"
plateau_manifest "$dir"
[ -s "$dir/files.tsv" ] || die "the manifest lists no files"
hash="$(sha256sum "$dir/items.parquet" | cut -d' ' -f1)"
if [ "${PLATEAU_FORCE:-0}" != 1 ] && [ "$hash" = "$(state_get manifest_sha256)" ] \
   && [ "$(table_rows plateau_buildings)" -gt 0 ]; then
    log "the manifest has not changed since the last load; nothing to do"
    exit 0
fi
log "$(cut -f1 "$dir/files.tsv" | sort -u | wc -l) datasets, $(wc -l < "$dir/files.tsv") files, $(awk -F'\t' '{n += $4} END {printf "%.1f", n / 2^30}' "$dir/files.tsv") GiB"

plateau_download "$dir"
# Files the manifest no longer lists - a municipality that was re-converted under another name -
# would otherwise be read by the globs.
comm -23 <(ls "$dir/files" | sort) <(awk -F'\t' '{n = split($3, p, "/"); print p[n]}' "$dir/files.tsv" | sort) \
    | while read -r f; do rm -f "$dir/files/$f"; done

plateau_build "$dir"
state_set manifest_sha256 "$hash"
rm -rf "$dir/files"
log "done: $(printf "%'d" "$(table_rows plateau_buildings)") buildings in $(table_rows plateau_datasets) datasets"
