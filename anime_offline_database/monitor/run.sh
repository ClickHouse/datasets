#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows anime_offline_database 38000

assert_query "the whole table is one release" "
    SELECT uniqExact(release) = 1 AND uniqExact(last_update) = 1 FROM \`$DB\`.anime_offline_database"
# Releases have been irregular - April to July 2026 was three months - so this only catches a
# project that has stopped, or a loader that has.
assert_query "the release loaded is less than a year old" "
    SELECT max(last_update) >= today() - INTERVAL 1 YEAR FROM \`$DB\`.anime_offline_database"
assert_query "every entry has at least one source" "
    SELECT countIf(length(sources) = 0) = 0 FROM \`$DB\`.anime_offline_database"
# The id arrays are pulled out of sources by pattern; if a site changed its URL scheme the
# column would silently go empty.
assert_query "each of the four id columns is populated for thousands of entries" "
    SELECT countIf(length(myanimelist_ids) > 0) > 25000 AND countIf(length(anilist_ids) > 0) > 15000
       AND countIf(length(anidb_ids) > 0) > 10000 AND countIf(length(kitsu_ids) > 0) > 15000
    FROM \`$DB\`.anime_offline_database"
assert_query "types and statuses are the documented ones" "
    SELECT countIf(type NOT IN ('TV', 'MOVIE', 'OVA', 'ONA', 'SPECIAL', 'UNKNOWN')) = 0
       AND countIf(status NOT IN ('FINISHED', 'ONGOING', 'UPCOMING', 'UNKNOWN')) = 0
    FROM \`$DB\`.anime_offline_database"
assert_query "scores are on the 1-10 scale" "
    SELECT min(score_median) >= 1 AND max(score_median) <= 10 FROM \`$DB\`.anime_offline_database"

monitor_finish
