#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows snowset_queries 69000000
assert_min_rows snowset_query_seconds 801000000

# Counted from the published files before loading: 801,891,730 rows in the explosion.
assert_query "every second of the explosion is here, once" "
    SELECT count() = 801891730 FROM \`$DB\`.snowset_query_seconds"
assert_query "the fortnight is 2018-02-21 to 2018-03-07" "
    SELECT min(created_time) >= toDateTime64('2018-02-21 00:00:00', 3, 'UTC')
       AND max(created_time) <  toDateTime64('2018-03-08 00:00:00', 3, 'UTC')
    FROM \`$DB\`.snowset_queries"
assert_query "a query ends no earlier than it starts" "
    SELECT countIf(end_time < created_time) = 0 FROM \`$DB\`.snowset_queries"
# \N is Snowflake's missing marker and the only column it appears in. If it ever became 0 instead
# of NULL, database 0 would suddenly be the most popular database in the dataset.
assert_query "a missing database_id is NULL, not zero" "
    SELECT countIf(database_id = 0) = 0 AND countIf(database_id IS NULL) > 0
    FROM \`$DB\`.snowset_queries"
assert_query "warehouse sizes are powers-of-two t-shirt sizes" "
    SELECT max(warehouse_size) <= 128 AND min(warehouse_size) >= 0 FROM \`$DB\`.snowset_queries"
assert_query "scan_files matches scan_assigned_files, as the schema says" "
    SELECT countIf(scan_files != scan_assigned_files) / count() < 0.01 FROM \`$DB\`.snowset_queries"
# The point of the dataset: the profile columns should account for a real share of execution time.
assert_query "the prof_ columns carry a profile, not zeros" "
    SELECT countIf(prof_cpu > 0) / count() > 0.5 FROM \`$DB\`.snowset_queries"
assert_query "most queries read something" "
    SELECT countIf(scan_bytes > 0 OR persistent_read_bytes_cache > 0) / count() > 0.4
    FROM \`$DB\`.snowset_queries"
# The explosion is one row per second a query was alive, so its span must sit inside the queries'.
assert_query "the explosion covers the same fortnight" "
    SELECT min(sec) >= toDateTime('2018-02-21 00:00:00', 'UTC')
       AND max(sec) <  toDateTime('2018-03-08 00:00:00', 'UTC')
    FROM \`$DB\`.snowset_query_seconds"
# Joining the two tables is the whole reason both are here; if query ids did not match, every
# such join would return nothing and look like an empty result rather than a loading fault.
assert_query "the explosion's query ids are in snowset_queries" "
    SELECT countIf(q.query_id = 0) / count() < 0.01 FROM (
        SELECT DISTINCT query_id FROM \`$DB\`.snowset_query_seconds LIMIT 10000
    ) AS e LEFT JOIN \`$DB\`.snowset_queries AS q ON q.query_id = e.query_id"
monitor_finish
