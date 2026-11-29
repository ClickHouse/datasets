#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 8 3 * *
# timeout: 3h
# JARVIS releases a new version of a dataset every year or two (dft_3d: 2021-08, 2022-12,
# 2025-09). Monthly, the figshare article of each dataset is asked for its newest file - nine small
# API calls - and a table is rebuilt only when one of its files has changed.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

jarvis_run
