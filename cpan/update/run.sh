#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 10 4 * * 3
# timeout: 8h
# disk: 30G
# Weekly. CPAN takes a few hundred uploads a day against forty-four thousand distributions, and
# the index names only the newest of each, so re-reading 15 GB daily would move a fraction of a
# percent of the rows. A run that finds the index unchanged exits having downloaded one file.
#
# The whole thing is replaced. A distribution's newest release changes and old ones leave the
# index; appending would keep archives CPAN no longer points at.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

cpan_run

log "done: $(table_rows cpan_distributions) distributions, $(table_rows cpan_lines) lines"
