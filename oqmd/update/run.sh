#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 6 5 * *
# timeout: 8h
# Monthly, on the 5th. OQMD publishes a new dump about once a year (v1.6 November 2023, v1.7 May
# 2025, v1.8 February 2026), each a complete database. This reads the download page, takes the
# highest version linked, and compares its name, size, ETag and date with the ledger: one page and
# one HEAD when nothing changed; a full reload when something did.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget pigz zstd python3
create_tables

oqmd_run "${OQMD_FORCE:-0}"
