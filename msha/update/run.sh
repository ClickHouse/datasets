#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 14 * * 6
# timeout: 6h
# Saturdays: MSHA regenerates every zip on Friday afternoon (US Eastern) as a complete replacement.
# Every data set is downloaded again (fetch() skips one whose size and Last-Modified are unchanged)
# and reloaded whole if its SHA-256 differs from the one in the ledger. A week MSHA postpones - its
# page says so when it happens - is therefore a no-op, and the monitor's freshness check is what
# notices if it goes on for weeks.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip
create_tables
msha_load_all
