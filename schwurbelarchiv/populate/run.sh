#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 3h
# The Schwurbelarchiv, version 2.1: metadata of 57.8 million Telegram messages.
# One Parquet file from Zenodo, checked against the MD5 Zenodo publishes, loaded through a staging
# table that must hold exactly its rows. Idempotent: skipped when the row count already matches.
#   FORCE_RELOAD=1  load again even if the count matches
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aria2
create_tables

TABLE=schwurbelarchiv
RECORD=25108286
FILE=schwurbelarchiv_v2_1_metadata.parquet
BYTES=3233526198
MD5=51a77990f2d5636d77e208885dd9174b
ROWS=57793448

if [ "${FORCE_RELOAD:-0}" != 1 ] && [ "$(table_rows "$TABLE")" = "$ROWS" ]; then
    log "$TABLE already holds all $ROWS rows"
    exit 0
fi

f="$WORK_DIR/$FILE"
md5_ok() { [ "$(stat -c %s "$f" 2>/dev/null)" = "$BYTES" ] && [ ! -f "$f.aria2" ] && [ "$(md5sum "$f" | cut -d' ' -f1)" = "$MD5" ]; }
if ! md5_ok; then
    log "downloading $FILE from Zenodo"
    # Zenodo serves one connection slowly and honours ranges.
    aria2c -c -x 8 -s 8 -k 16M --file-allocation=none --max-tries=20 --retry-wait=30 --allow-overwrite=true \
        --summary-interval=0 --console-log-level=warn -d "$WORK_DIR" -o "$FILE" \
        "https://zenodo.org/api/records/$RECORD/files/$FILE/content" || die "the download failed"
    md5_ok || die "$FILE does not match the size and MD5 Zenodo publishes"
fi

log "loading $TABLE"
staged="$(create_staging "$TABLE")"
CH_INSERT_ARGS=(--min_insert_block_size_rows 0 --min_insert_block_size_bytes 1073741824)
if ! ch_insert_local "$staged" "$(sed "s#__FILE__#$f#" "$DATASET_DIR/extract/select.sql")" --max_threads 8 \
    || [ "$(table_rows "$staged")" != "$ROWS" ]; then
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
    die "$TABLE did not load to exactly $ROWS rows"
fi
replace_from_staging "$TABLE" "$staged" move
log "$TABLE: $(table_rows "$TABLE") rows; the file stays in $WORK_DIR for a reload"
