#!/usr/bin/env bash
# runner: inline
# mode: once
# Loads the three MgBench log tables from datasets.clickhouse.com.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
for i in 1 2 3; do
    full_load "mgbench_logs$i" "SELECT * FROM url('https://datasets.clickhouse.com/mgbench$i.csv.xz', 'CSVWithNames')"
    log "mgbench_logs$i: $(table_rows "mgbench_logs$i") rows"
done
