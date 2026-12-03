#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 45 11 * * *
# timeout: 30m
# disk: 1G
# SSLBL adds certificates most days and YARAify rules arrive continuously; Feodo Tracker's list and
# the JA3 list are frozen but cost nothing to reread. Every run rebuilds all four tables.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

abusech_run

log "done: $(table_rows abuse_ch_ssl_certificates) certificates, $(table_rows abuse_ch_feodo_c2) C2 servers, $(table_rows abuse_ch_yara_rules) YARA rules"
