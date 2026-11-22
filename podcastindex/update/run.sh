#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 5 * * *
# timeout: 4h
# The snapshot is rebuilt daily at no fixed hour, so this asks every morning and does nothing
# unless the ETag has changed. One HEAD when there is nothing new; 1.8 GB when there is.
#
# The whole table is replaced. The snapshot is a dump of a live database and feeds leave it -
# duplicates that got merged, feeds whose owner asked to be removed - so appending would keep
# rows the index itself no longer has.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl tar
create_tables

podcastindex_run

log "done: $(table_rows podcasts) feeds"
