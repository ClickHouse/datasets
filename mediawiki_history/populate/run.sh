#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 50G
# mode: once
# timeout: 240h
# Loads one MediaWiki History snapshot: every revision, page and user event of every Wikimedia wiki
# since 2001. Each file is downloaded, parsed by clickhouse-local and streamed to the writer, so only
# MWH_JOBS files are on local disk at a time. MWH_WIKIS=enwiki,dewiki loads a subset, MWH_SNAPSHOT=YYYY-MM
# pins a snapshot, MWH_RESTART=1 discards a half-finished build, MWH_JOBS sets the parallelism.
#
#   populate/run.sh --unit <snapshot> <wiki> <range> <file> <bytes>   one file (what the workers run,
#                                                                     for update/run.sh as well)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
if [ "${1:-}" = --unit ]; then
    shift
    mwh_load_file "$@"
    exit
fi
ensure_prereqs clickhouse curl
create_tables
snap="${MWH_SNAPSHOT:-$(mwh_latest_snapshot)}"
[ -n "$snap" ] || die "could not determine the latest snapshot from $MWH_BASE"
log "loading snapshot $snap${MWH_WIKIS:+ (wikis: $MWH_WIKIS)}"
mwh_load "$snap"
log "done: $(table_rows mediawiki_history) events from $(ch_query "SELECT count() FROM \`$DB\`.mediawiki_history_files") files"
