#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 14 * * 1,4
# timeout: 6h
# Builds land continuously, Salmonella and E. coli several times a week. Twice weekly, the whole
# set is re-read (about 2.6 GB of TSV, twice: once to count, once to load) and both tables replaced.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

pd_run
