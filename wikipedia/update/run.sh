#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 4 12 * *
# timeout: 240h
# Adds dump files that are not in the ledger yet - a wiki that has appeared, or a split that
# has grown a part. It does NOT refresh a wiki whose dump has moved on.
#
# That is deliberate. Wikimedia publishes a new pages-meta-current for every wiki twice a
# month, and the table is a snapshot keyed on (wiki, namespace, title) with no partitions, so
# replacing one wiki's rows means rewriting the table. Refreshing the lot is 148 GB of
# download and a full rebuild, which is a thing to decide rather than a thing to schedule:
#
#     WIKIPEDIA_REBUILD=1 lib/run.sh wikipedia populate --local
#
# For what changed between dumps, `mediawiki_history` has every revision's metadata and
# `wikipedia_edits` has the live stream; neither needs this table rebuilt.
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
