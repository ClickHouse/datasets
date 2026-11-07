#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# Every cycle from 1980 to the current one, seven kinds of file each: candidates, committees,
# their linkage, individual contributions, committee contributions, transfers and operating
# expenditures. About 23 GB of zips.
#
# A kind is the unit of work: all its cycles go into a staging table and the table is swapped
# whole, because the FEC restates a cycle for months after it ends.
#
#   FEC_ONLY="cn cm"   only these kinds
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables
fec_load
log "done: $(table_rows fec_individual_contributions) individual contributions"
