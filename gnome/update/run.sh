#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 50 5 4 * *
# timeout: 3h
# Monthly, on the 4th. The bucket has changed three times in a year (Nov 2023, Sep and Dec 2024),
# each time by replacing whole objects, so this compares every object's GCS generation, size and MD5
# with the ledger - five metadata requests - and reloads all four tables when any differ.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

gnome_run "${GNOME_FORCE:-0}"
