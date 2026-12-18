#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 4 9 * *
# timeout: 2h
# Monthly, on the 9th. The AMCSD adds structures a few times a year as the journals publish them
# and regenerates the archive when it does; the run downloads cif.zip (65 MB), compares its
# sha256 with the last load's, and reloads the table whole only when the file changed.
# AMCSD_FORCE=1 reloads anyway.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

amcsd_run
