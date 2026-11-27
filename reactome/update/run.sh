#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 9 * * 3
# timeout: 2h
# Reactome releases quarterly. Weekly, one request for the release number; a reload when it moves.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

re_run
