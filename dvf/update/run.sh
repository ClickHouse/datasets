#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 5 * * 1
# timeout: 6h
# DVF is released twice a year (April and October), on no fixed day, so this asks the data.gouv.fr
# API every Monday whether the set of files has changed, and rebuilds only if it has. A week of
# lag on a half-yearly release is nothing; the check itself is one API call.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl wget
create_tables
dvf_build
