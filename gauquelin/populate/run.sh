#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 1h
# The Open Gauquelin Database: one 28 MB zip holding a PostgreSQL dump, checked against the MD5 of
# the release this loader was written for (2023-08-20) and mirrored to raw/. parse.py flattens its
# JSON into one file per table, and each table goes through a staging table that must hold exactly
# the expected rows. Idempotent: a table whose row count already matches is skipped.
#   GAUQUELIN_FORCE=1  reload every table even if its count matches
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse curl
command -v unzip >/dev/null || apt_install unzip
create_tables

GAUQUELIN_URL="https://opengauquelin.org/download/ogdb-pg-dump.zip"
GAUQUELIN_MD5="035e4149f2963d63b65e6a2d41b2d5c1"
GAUQUELIN_TABLES=("persons 25869" "records 36555" "groups 166" "issues 2327" "sources 48")

pending=()
for spec in "${GAUQUELIN_TABLES[@]}"; do
    read -r t n <<<"$spec"
    if [ "${GAUQUELIN_FORCE:-0}" = 1 ] || [ "$(table_rows "gauquelin_$t")" != "$n" ]; then pending+=("$spec"); fi
done
[ ${#pending[@]} -gt 0 ] || { log "all five tables hold their rows"; exit 0; }

zip="$WORK_DIR/ogdb-pg-dump.zip"
md5_ok() { [ -f "$zip" ] && [ "$(md5sum "$zip" | cut -d' ' -f1)" = "$GAUQUELIN_MD5" ]; }
if ! md5_ok; then
    rm -f "$zip"
    # The mirror is only written after the check, so a changed or truncated file never reaches it.
    if ! { r2_configured && r2_exists "$(r2_raw_prefix ogdb-pg-dump.zip)" \
           && fetch "$(r2_public_url "$(r2_raw_prefix ogdb-pg-dump.zip)")" "$zip" && md5_ok; }; then
        rm -f "$zip"
        fetch "$GAUQUELIN_URL" "$zip"
        md5_ok || die "ogdb-pg-dump.zip is not the release of 2023-08-20: check what changed, then update the MD5 and the row counts"
        if r2_configured; then r2_upload "$zip" "$(r2_raw_prefix ogdb-pg-dump.zip)"; fi
    fi
fi

rm -rf "$WORK_DIR/dump" "$WORK_DIR/parsed"; mkdir -p "$WORK_DIR/dump"
unzip -qo "$zip" -d "$WORK_DIR/dump"
python3 -I "$DATASET_DIR/parse.py" "$WORK_DIR/dump/ogdb-pg-dump" "$WORK_DIR/parsed" || die "parse.py failed"

for spec in "${pending[@]}"; do
    read -r t n <<<"$spec"
    table="gauquelin_$t"
    # The file is read with the table's own column names and types, so a missing or misnamed field
    # cannot turn into a default without a word: unknown fields are an error.
    structure="$(ch_query "SELECT arrayStringConcat(groupArray(concat('\`', name, '\` ', type)), ', ')
        FROM (SELECT name, type FROM system.columns WHERE database = '$DB' AND table = '$table' ORDER BY position) FORMAT TSVRaw")"
    log "loading $table"
    staged="$(create_staging "$table")"
    if ! ch_insert_local "$staged" "SELECT * FROM file('$WORK_DIR/parsed/$t.jsonl', JSONEachRow, \$\$$structure\$\$)" \
            --input_format_skip_unknown_fields 0 --input_format_null_as_default 0 \
            --input_format_defaults_for_omitted_fields 0 --input_format_allow_errors_num 0 \
        || [ "$(table_rows "$staged")" != "$n" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
        die "$table did not load to exactly $n rows"
    fi
    replace_from_staging "$table" "$staged" move
    log "$table: $(table_rows "$table") rows"
done
rm -rf "$WORK_DIR/dump" "$WORK_DIR/parsed"
