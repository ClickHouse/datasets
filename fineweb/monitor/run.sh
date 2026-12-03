#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Hugging Face's own count for the default configuration at the pinned revision.
assert_min_rows fineweb 25886364489
assert_min_rows fineweb_files 1
# Measured independently: the ledger's counts come from each file's Parquet footer, the table's
# from the table. A file inserted twice, or recorded without its rows, breaks this.
assert_query "the table holds what the ledger says was loaded" "
    SELECT (SELECT count() FROM \`$DB\`.fineweb) = (SELECT sum(rows) FROM \`$DB\`.fineweb_files)"
assert_query "every file is in the ledger once, from one revision" "
    SELECT count() = uniqExact(path) AND uniqExact(revision) = 1 FROM \`$DB\`.fineweb_files"
# The leading key column, so these read the primary index and almost nothing else.
assert_query "every page has a domain" "SELECT count() = 0 FROM \`$DB\`.fineweb WHERE domain = ''"
assert_query "Wikipedia is there, from many snapshots" "
    SELECT count() > 1000000 AND uniqExact(dump) > 100 FROM \`$DB\`.fineweb WHERE domain = 'en.wikipedia.org'"
assert_query "27,468 files of 110 snapshots, CC-MAIN-2013-20 to CC-MAIN-2025-26" "
    SELECT count() = 27468 AND uniqExact(extract(path, '^data/([^/]+)/')) = 110
       AND min(path) LIKE 'data/CC-MAIN-2013-20/%' AND max(path) LIKE 'data/CC-MAIN-2025-26/%'
    FROM \`$DB\`.fineweb_files"

monitor_finish
