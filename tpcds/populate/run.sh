#!/usr/bin/env bash
# runner: machine
# cpu: 32
# memory: 128G
# disk: 800G
# mode: once
# timeout: 48h
# Generates TPC-DS at scale factor 100 with dsdgen (tpcds-kit) and loads the 24 tables.
# Set TPCDS_SCALE to change the scale factor.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aws git make gcc
apt_install flex bison byacc >/dev/null 2>&1 || true
create_tables
SF="${TPCDS_SCALE:-100}"
PAR="$(nproc)"
cd "$WORK_DIR"
[ -d tpcds-kit ] || git clone -q https://github.com/gregrahn/tpcds-kit.git
(cd tpcds-kit/tools && make -s OS=LINUX >/dev/null)
mkdir -p data
if [ ! -f data/.generated ]; then
    log "generating scale factor $SF with $PAR processes"
    (cd tpcds-kit/tools && seq 1 "$PAR" | xargs -P "$PAR" -I{} ./dsdgen -scale "$SF" -dir "$WORK_DIR/data" -parallel "$PAR" -child {} -force -quiet Y)
    touch data/.generated
fi
r2_upload_dir data "$(r2_raw_prefix "sf$SF")"
for f in "$DATASET_DIR"/tpcds_*.sql; do
    t="$(basename "$f" .sql)"; src="${t#tpcds_}"
    s="$(create_staging "$t")"
    log "loading $t"
    for part in data/${src}_[0-9]*_"$PAR".dat data/$src.dat; do
        [ -f "$part" ] || continue
        ch --format_csv_delimiter '|' --input_format_csv_empty_as_default 1 --input_format_defaults_for_omitted_fields 1 --input_format_csv_allow_whitespace_or_tab_as_delimiter 0 \
           --query "INSERT INTO \`$DB\`.\`$s\` FORMAT CSV" < "$part"
    done
    replace_from_staging "$t" "$s"
    log "$t: $(table_rows "$t") rows"
done
