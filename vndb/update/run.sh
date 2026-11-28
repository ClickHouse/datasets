#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 9 * * *
# timeout: 6h
# VNDB makes its export at about 08:00 UTC every day. Daily, because the export is a snapshot
# that users withdraw data from, and VNDB asks republishers to follow it; tables whose content
# has not changed are not swapped, so a quiet day costs a download and a conversion.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 zstd
create_tables
vndb_run
