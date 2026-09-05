#!/usr/bin/env bash
# runner: machine
# cpu: 8
# memory: 32G
# disk: 100G
# mode: once
# timeout: 12h
# Generates TPC-DS at scale factor 10 with dsdgen (tpcds-kit) and loads the 24 tables.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aws git make gcc
apt_install flex bison byacc >/dev/null 2>&1 || true
create_tables
SF=10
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
r2_upload_dir data "$(r2_raw_prefix dat)"
for f in "$DATASET_DIR"/tpcds_sf10_*.sql; do
    t="$(basename "$f" .sql)"; src="${t#tpcds_sf10_}"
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
