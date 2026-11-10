#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# disk: 200G
# Every page of every Wikipedia: 364 languages, every namespace, 148 GB compressed in 607
# files. Resumable from wikipedia_files, which records a file at a time.
#
#   WIKI_ONLY="cowiki gnwiki"   only these wikis
#   WIKI_JOBS=3                 downloads at a time; the Foundation rate-limits, do not raise
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--file" ]; then wiki_one "$2" "$3" "$4"; exit $?; fi

ensure_prereqs clickhouse curl lbzip2 python3
create_tables
if [ "${WIKIPEDIA_REBUILD:-0}" = 1 ]; then
    log "rebuilding: emptying the tables and taking every wiki's newest dump"
    ch_query "TRUNCATE TABLE \`$DB\`.wikipedia"
    ch_query "TRUNCATE TABLE \`$DB\`.wikipedia_namespaces"
    ch_query "TRUNCATE TABLE \`$DB\`.wikipedia_files"
fi
wiki_backfill
log "done: $(table_rows wikipedia) pages from $(ch_query "SELECT uniqExact(wiki) FROM \`$DB\`.wikipedia_files FINAL") wiki(s)"
