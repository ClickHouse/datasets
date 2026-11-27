#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# The first load: every provider's metadata CSV, ~100 GB read with url(), nothing stored locally.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

af_run
