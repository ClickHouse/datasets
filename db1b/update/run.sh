#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 6 * * 2
# timeout: 12h
# Takes any quarter BTS has released since the last run.
#
# DB1B appears quarterly, months after the quarter ends (2025 Q2 was posted on 2025-10-06, and
# nothing later was out on 2026-11-27), and on no fixed day, so a weekly look is plenty. It is the
# same code as populate: every quarter not in the ledger is probed by HEAD, a 404 means "not yet",
# and only what BTS has published is loaded. A quarter BTS re-issues after it has been loaded is
# not picked up; see the README for the reload.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl wget unzip
create_tables
db1b_run
