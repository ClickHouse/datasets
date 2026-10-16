#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 14 * * 1
# timeout: 6h
# Mondays. The FCC regenerates the complete file on Sunday morning US Eastern - the one loaded on
# 2026-10-16 was stamped "Sun Oct 11 09:18:07 EDT 2026" - so Monday afternoon UTC is comfortably
# after it without racing the regeneration.
#
# Each run replaces both tables with the new snapshot. The FCC publishes daily transaction files as
# well (l_am_<dow>.zip, a few tens of kilobytes), which would make this incremental; they are not
# used, because a 197 MB weekly download is cheaper than the code to apply six days of diffs
# correctly and then prove that it did.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
create_tables
fcc_load
