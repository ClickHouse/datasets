#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 8h
# Sixty-nine domains, 1.5 GB of zips, about 171 million observations. An hour, and identical to
# the update script - every table is replaced whole.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
faostat_run
