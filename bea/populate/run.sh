#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# Five files, 85 MB, 3.55 million observations. A minute, and the same as the update script -
# every table is replaced whole, so running it twice leaves what running it once did.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
bea_run
