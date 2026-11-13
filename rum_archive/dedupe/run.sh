#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# mode: once
# timeout: 72h
# Removes the duplicate loads of every day, keeping the most recent.
#
# Needed once, because of the bug fixed in populate/run.sh: the "have I already loaded this
# day" test was `printf '%s\n' "${loaded[@]}" | grep -qx "$feed $day"`, and under
# `set -o pipefail` that pipeline reports 141 instead of 0 as soon as the list outgrows the
# 64 KB pipe buffer - grep exits on the first match and SIGPIPEs the printf. So the test read
# as false exactly when it was true, and the nightly update re-extracted and re-inserted the
# entire five-year history every night. rum_archive_page_loads reached 22.5 billion rows where
# 2.1 billion was the answer, and 9.38 TiB where 1 TiB was.
#
# Each load stamped its own `retrieved_at` (now() is constant within a query), and every copy
# of a day is identical - verified: 2022-06-01 akamai appears twelve times with exactly
# 1,658,886 rows each. So keeping the newest retrieved_at per (feed, date) is exact.
#
#   RUM_DEDUPE_TARGETS="rum_archive_resources"   just this one
#
# Run this and nothing else against rum_archive. replace_from_staging is atomic per partition
# but not isolated: the INSERT that builds the replacement reads the target, so a second
# rebuild overlapping the first reads a table that is changing underneath it. That happened
# on 2026-11-13 - a manual swap with DATASETS_NO_LOCK=1 while this action was running - and
# left rum_archive_resources at exactly twice its ledger count, duplicated *within* one
# retrieved_at, which nothing in the rows can undo. The dataset lock prevents it; do not
# bypass the lock to "help".
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables

for t in ${RUM_DEDUPE_TARGETS:-rum_archive_resources rum_archive_page_loads}; do
    before="$(table_rows "$t")"
    # rum_archive_resources has one feed and therefore no feed column; page_loads is the union
    # of five and has one. The grouping has to match.
    key="date"
    [ "$(ch_query "SELECT count() FROM system.columns
                   WHERE database = '$DB' AND table = '$t' AND name = 'feed'")" = 1 ] && key="feed, date"
    log "$t: $before rows, deduplicating on ($key, retrieved_at)"

    s="$(create_staging "$t")"
    ch_query "INSERT INTO \`$DB\`.\`$s\`
        SELECT t.* FROM \`$DB\`.\`$t\` AS t
        INNER JOIN (SELECT $key, max(retrieved_at) AS keep FROM \`$DB\`.\`$t\` GROUP BY $key) AS k
            USING ($key)
        WHERE t.retrieved_at = k.keep
        SETTINGS max_insert_threads = 8, max_memory_usage = 60000000000,
                 min_insert_block_size_rows = 4194304"
    after="$(table_rows "$s")"
    [ "$after" -gt 0 ] || die "$t: deduplication produced nothing"
    [ "$after" -le "$before" ] || die "$t: deduplication produced more rows than it started with"
    log "$t: $before -> $after rows ($(( 100 * after / before ))% kept)"
    replace_from_staging "$t" "$s" move
done
log "done"
