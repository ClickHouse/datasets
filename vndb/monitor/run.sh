#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The sizes on 2026-11-28, less some headroom. VNDB only grows, except that users can withdraw
# their lists from the export, so the user-contributed tables get more slack than the catalogue.
assert_min_rows vndb_vn 65000
assert_min_rows vndb_releases 155000
assert_min_rows vndb_chars 165000
assert_min_rows vndb_producers 29000
assert_min_rows vndb_staff 53000
assert_min_rows vndb_tags 2900
assert_min_rows vndb_traits 3200
assert_min_rows vndb_users 120000
assert_min_rows vndb_ulist_vns 9000000
assert_min_rows vndb_tags_vn 1700000
assert_min_rows vndb_votes 1800000

# Daily export, daily load. Three days is a missed run and then some.
assert_query "the last export loaded is at most three days old" "
    SELECT max(dump) >= now() - INTERVAL 3 DAY FROM \`$DB\`.vndb_snapshot"

# Every table has a ledger row for the newest export, and holds exactly the rows that row says.
# A table missing from the latest export means the run died part way; a count that disagrees
# means a swap went wrong or something wrote to the table besides the loader.
assert_query "every table is at the newest export, with the row count the ledger recorded" "
    WITH (SELECT max(dump) FROM \`$DB\`.vndb_snapshot) AS latest
    SELECT count() = (SELECT count() FROM system.tables WHERE database = '$DB'
                      AND startsWith(name, 'vndb_') AND name != 'vndb_snapshot'
                      AND NOT endsWith(name, '_staging'))
       AND countIf(l.rows != p.rows) = 0
    FROM (SELECT table, rows FROM \`$DB\`.vndb_snapshot FINAL WHERE dump = latest) AS l
    LEFT JOIN (SELECT table, sum(rows) AS rows FROM system.parts
               WHERE database = '$DB' AND active GROUP BY table) AS p USING (table)"

# The export is internally consistent - these all held with zero exceptions on 2026-11-28. A
# dangling reference means two tables came from different exports.
assert_query "every release points at visual novels that are loaded" "
    SELECT countIf(vid NOT IN (SELECT id FROM \`$DB\`.vndb_vn)) = 0 FROM \`$DB\`.vndb_releases_vn"
assert_query "every list entry belongs to a user and a visual novel that are loaded" "
    SELECT countIf(uid NOT IN (SELECT id FROM \`$DB\`.vndb_users)) = 0
       AND countIf(vid NOT IN (SELECT id FROM \`$DB\`.vndb_vn)) = 0
    FROM \`$DB\`.vndb_ulist_vns"
assert_query "every tag vote is for a tag that exists" "
    SELECT countIf(tag NOT IN (SELECT id FROM \`$DB\`.vndb_tags)) = 0 FROM \`$DB\`.vndb_tags_vn"
assert_query "every visual novel has a title in its original language" "
    SELECT countIf((id, olang) NOT IN (SELECT id, lang FROM \`$DB\`.vndb_vn_titles)) = 0
    FROM \`$DB\`.vndb_vn"

# Votes are 10 to 100 everywhere VNDB stores them; a 1-10 value would mean a format change.
assert_query "votes are between 10 and 100" "
    SELECT min(vote) = 10 AND max(vote) = 100 FROM \`$DB\`.vndb_votes"
assert_query "list votes are between 10 and 100" "
    SELECT min(vote) >= 10 AND max(vote) <= 100 FROM \`$DB\`.vndb_ulist_vns WHERE vote IS NOT NULL"
assert_query "the vote file refers to visual novels and users that are loaded" "
    SELECT countIf(vid NOT IN (SELECT id FROM \`$DB\`.vndb_vn)) = 0
       AND countIf(uid NOT IN (SELECT id FROM \`$DB\`.vndb_users)) = 0
    FROM \`$DB\`.vndb_votes"
assert_unique vndb_vn id

monitor_finish
