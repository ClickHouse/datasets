#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 50G
# mode: once
# timeout: 240h
# Loads one MediaWiki History snapshot: every revision, page and user event of every Wikimedia wiki
# since 2001. The files are read straight from dumps.wikimedia.org by the writer (url() decompresses
# bzip2), so this needs little local disk. MWH_WIKIS=enwiki,dewiki loads a subset, MWH_SNAPSHOT=YYYY-MM
# pins a snapshot, MWH_RESTART=1 discards a half-finished build.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
snap="${MWH_SNAPSHOT:-$(mwh_latest_snapshot)}"
[ -n "$snap" ] || die "could not determine the latest snapshot from $MWH_BASE"
log "loading snapshot $snap${MWH_WIKIS:+ (wikis: $MWH_WIKIS)}"
mwh_load "$snap"
log "done: $(table_rows mediawiki_history) events from $(ch_query "SELECT count() FROM \`$DB\`.mediawiki_history_files") files"
