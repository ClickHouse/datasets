#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 6 12 * *
# timeout: 48h
# Monthly, on the 12th: ask GRO.data for every compilation's file list and reload everything if
# any version, file or checksum differs from what is published. DIGIS regenerates the precompiled
# files from the live database a few times a year (2024-12, 2025-12 for some, 2026-09), each a new
# dataset version; between releases this is twelve metadata requests and nothing else. A run
# that a slow GRO.data cut short is resumed by the next one.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
georoc_reload --if-changed
