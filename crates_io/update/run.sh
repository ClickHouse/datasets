#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 50 2 * * 4
# timeout: 24h
# disk: 60G
# Weekly. crates.io takes a few hundred publishes a day against 375,000 crates, and only the
# newest version of each is here, so a daily run would re-fetch 140 GB to move a fraction of a
# percent of the rows. A run that finds the registry unchanged exits having read the dump.
#
# The whole thing is replaced. A crate's newest version changes, and yanking one changes which
# version is current - appending would keep code Cargo would no longer choose.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

crates_run

log "done: $(table_rows crates_io_crates) crates, $(table_rows crates_io_lines) lines"
