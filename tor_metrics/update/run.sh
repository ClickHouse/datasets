#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 9 * * *
# timeout: 6h
# disk: 10G
# CollecTor re-issues the current month's archive of each type once a day, between about 04:00
# and 08:00 UTC, with the new day appended, and gives the previous month's a final rewrite a few
# days into the next. Each such archive has a new Last-Modified in the listing, so the ledger
# reports it pending; it is downloaded again (26 MB of consensuses, up to ~500 MB of server
# descriptors, 15 MB of exit lists) and only the rows the tables do not have yet are added.
#
# The /recent/ directory (the last 72 hours, as single files) is not used: one code path for
# both, at the cost of the tables being up to a day and a half behind the network.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl xz python3
create_tables

tor_run

log "done: $(table_rows tor_consensus_entries) consensus entries, $(table_rows tor_server_descriptors) server descriptors, $(table_rows tor_exit_lists) exit-list rows"
