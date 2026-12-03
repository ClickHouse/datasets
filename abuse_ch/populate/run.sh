#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 30m
# disk: 1G
# Feodo Tracker, the SSL Blacklist and YARAify's rules: four abuse.ch exports, under 5 MB, into
# four tables. The same code path as the daily update, so this exists to be the first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

abusech_run

log "done: $(table_rows abuse_ch_ssl_certificates) certificates, $(table_rows abuse_ch_feodo_c2) C2 servers, $(table_rows abuse_ch_yara_rules) YARA rules"
