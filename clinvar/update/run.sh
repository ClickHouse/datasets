#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 11 * * 2
# timeout: 3h
# ClinVar rebuilds the tab-delimited files weekly (variant_summary on Mondays, the others around
# the weekend). Tuesday mid-morning; two HEADs when nothing has changed.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

cv_run
