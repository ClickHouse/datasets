#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Loads USA Structures - about 125 million building footprints - from the Source Cooperative
# mirror, one GeoParquet part at a time. Resumable: a part already recorded is skipped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws
create_tables

files="$(usas_files)"
[ -n "$files" ] || die "the mirror listed no parquet parts"
log "$(wc -l <<<"$files") part(s) in the mirror"

for f in $files; do
    usas_loaded "$f" && continue
    usas_load_file "$f" || warn "$f: not loaded"
done
log "done: $(table_rows usa_structures) buildings"
