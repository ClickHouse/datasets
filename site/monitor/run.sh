#!/usr/bin/env bash
# runner: inline
# The website's own metadata, and the example queries it offers.
#
# The query check is the reason this file exists. `courtlistener/queries/01_what_is_loaded.sql`
# shipped with `ORDER BY rows DESC` on a UNION ALL - an alias from the first branch, not in
# scope for the union - and was found by a person clicking run on the website. A second,
# `govinfo/queries/01_what_is_loaded.sql`, had `countIf(became_law) AS became_law`, where the
# alias shadows the column for everything after it. Nothing in the collection looked at an
# example query between the moment it was written and the moment someone ran it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows site_datasets 100
assert_min_rows site_tables 400
assert_min_rows site_queries 1000

assert_query "every dataset directory has a row" "
    SELECT count() >= 140 FROM \`$DB\`.site_datasets FINAL"
assert_query "every dataset has a README" "
    SELECT countIf(empty(readme)) = 0 FROM \`$DB\`.site_datasets FINAL"
assert_query "every example has a title and a statement" "
    SELECT countIf(empty(title)) = 0 AND countIf(empty(sql)) = 0 FROM \`$DB\`.site_queries FINAL"
# One file, one row. A duplicate means a renamed file left its old row behind: the loader is a
# ReplacingMergeTree that is never truncated and so cannot express a deletion.
assert_query "an example file appears once" "
    SELECT count() = uniqExact((dataset, file)) FROM \`$DB\`.site_queries FINAL"
# The update times the pages show come from datasets.table_stats, appended hourly by
# lib/record-stats.sh. If that stops, nothing breaks - every "updated" on the site just quietly
# freezes at whenever it stopped, which reads as a collection nobody is maintaining.
assert_query "table_stats has a snapshot from the last two hours" "
    SELECT max(time) > now() - INTERVAL 2 HOUR FROM \`$DB\`.table_stats"
assert_query "every table with rows has a last update" "
    SELECT countIf(rows > 0 AND last_update = 0) = 0 FROM \`$DB\`.table_stats
    WHERE time = (SELECT max(time) FROM \`$DB\`.table_stats)"
# The star counts, copied daily from the private Cloud service by lib/record-stars.sh. The same
# failure would be quieter still: the counts would just stop moving.
assert_query "dataset_stars has a snapshot from the last two days" "
    SELECT max(time) > now() - INTERVAL 2 DAY FROM \`$DB\`.dataset_stars"
assert_query "every example points at a dataset that exists" "
    SELECT countIf(d.name = '') = 0 FROM \`$DB\`.site_queries AS q FINAL
    LEFT JOIN \`$DB\`.site_datasets AS d ON d.name = q.dataset"

# And the one that needs the server rather than the tables: EXPLAIN QUERY TREE over every
# example, which runs the analyser and reads no data. Slow - a client start per query - but
# this is a nightly.
if "$REPO_ROOT/lib/check-queries.sh" >/dev/null 2>"$WORK_DIR/broken.txt"; then
    log "ok: every example query resolves"
else
    monitor_fail "$(grep -cE '^[a-z0-9_]+/queries/' "$WORK_DIR/broken.txt") example quer(y|ies) no longer resolve"
    grep -E '^[a-z0-9_]+/queries/' "$WORK_DIR/broken.txt" | sed 's/^/      /' >&2
fi

monitor_finish
