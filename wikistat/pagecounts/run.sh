#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# disk: 200G
# pagecounts-raw, December 2007 to August 2016: 77,700 hourly files, about 3.7 TB compressed,
# into wikistat_pagecounts_old.
#
# Not an earlier slice of wikistat and not loaded into it - the two count different things and
# disagree ninefold. wikistat_pagecounts_old.sql has the measurement, and the fifteen months
# both archives cover are loaded here too so the ratio can be checked rather than believed.
#
# Its own action, and its own lock, because wikistat/populate is a nine-day job against a
# different source and this must not queue behind it.
#
#   PC_FIRST=2012-01 PC_LAST=2012-03   only these months
#   PC_JOBS=2                          downloads at a time; do not raise it
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# The worker: one hourly file. xargs runs PC_JOBS of these.
if [ "${1:-}" = "--hour" ]; then
    pc_one "$2" "$3"
    exit $?
fi

ensure_prereqs clickhouse curl
create_tables
pc_backfill
log "done: $(table_rows wikistat_pagecounts_old) rows from $(ch_query "SELECT count() FROM \`$DB\`.wikistat_pagecounts_old_files FINAL") hour(s)"
