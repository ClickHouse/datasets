#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# disk: 10G
# Every archive CollecTor holds of three descriptor types: hourly consensuses since 2007-10 (230
# archives, 4.6 GB xz), server descriptors since 2005-12 (251 archives, 53.5 GB xz) and TorDNSEL
# exit lists since 2010-02 (202 archives, 0.8 GB xz). One archive at a time per type: downloaded,
# streamed through xz and tar2tsv.py into clickhouse-local, staged, checked against the archive's
# own member and relay counts, and moved in. At most one archive (up to ~500 MB) is on disk per type.
#
# The same code path as the daily update, which loads whatever the ledger has not seen, so a
# restart resumes where the last run stopped.
#
#   TOR_TYPES="consensuses exit-lists"   only these types (default: all three)
#   TOR_JOBS=1                           types loaded in parallel (default 2)
#   TOR_FROM=2008-03 TOR_TO=2008-03      smoke tests only: a range of months
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl xz python3
create_tables

tor_run

log "done: $(table_rows tor_consensus_entries) consensus entries, $(table_rows tor_server_descriptors) server descriptors, $(table_rows tor_exit_lists) exit-list rows"
