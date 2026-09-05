#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Downloads the IMDb snapshot used by the Join Order Benchmark, re-encodes the PostgreSQL-style CSV
# (convert_csv.py from the ClickHouse repository) and loads the 21 tables.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aws wget python3
create_tables
cd "$WORK_DIR"
fetch "${JOB_IMDB_URL:-https://homepages.cwi.nl/~boncz/job/imdb.tgz}" imdb.tgz
r2_upload imdb.tgz "$(r2_raw_prefix imdb.tgz)"
mkdir -p imdb && tar xzf imdb.tgz -C imdb
for f in "$DATASET_DIR"/job_*.sql; do
    t="$(basename "$f" .sql)"; src="${t#job_}"
    csv="$(find imdb -name "$src.csv" | head -n1)"; [ -n "$csv" ] || die "$src.csv not found in imdb.tgz"
    s="$(create_staging "$t")"
    python3 "$DATASET_DIR/populate/convert_csv.py" < "$csv" | ch --query "INSERT INTO \`$DB\`.\`$s\` FORMAT CSV"
    replace_from_staging "$t" "$s"
    log "$t: $(table_rows "$t") rows"
done
rm -rf imdb
