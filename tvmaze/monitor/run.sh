#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Floors from the size of TVmaze on 2026-11-28 (91,605 shows in the index), less headroom. Only
# the first is measured; the rest are about half of what a random sample of 200 shows
# extrapolates to (6.3 M episodes, 270 k cast and 160 k crew credits, 210 k seasons), because
# episode counts are very skewed - daily soaps and news run to thousands. Raise them to the
# measured sizes after the first full load. TVmaze only grows, so a floor that fails is a load
# that lost data.
assert_min_rows tvmaze_shows 88000
assert_min_rows tvmaze_episodes 3000000
assert_min_rows tvmaze_cast 130000
assert_min_rows tvmaze_crew 80000
assert_min_rows tvmaze_seasons 100000
assert_min_rows tvmaze_people 100000
assert_min_rows tvmaze_networks 1000

# Against the source's own count: the update index, fetched now. A run that loaded some shows
# and was refused the rest still rebuilds the tables from what it has, and every row count above
# can be satisfied by most of TVmaze; this cannot.
index_n="$(curl -fsS --retry 3 --max-time 120 \
             -A "ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)" \
             https://api.tvmaze.com/updates/shows \
           | python3 -I -c 'import json, sys; print(len(json.load(sys.stdin)))' || echo 0)"
if [ "$index_n" -gt 0 ]; then
    assert_query "tvmaze_shows holds at least 99% of the $index_n shows TVmaze lists now" "
        SELECT count() >= 0.99 * $index_n FROM \`$DB\`.tvmaze_shows"
else
    monitor_fail "could not fetch TVmaze's update index to compare against"
fi

# Daily runs, and TVmaze changes something every day.
assert_query "the last rebuild is at most three days old" "
    SELECT max(built_at) >= now() - INTERVAL 3 DAY FROM \`$DB\`.tvmaze_builds"
assert_query "the newest show change loaded is at most three days old" "
    SELECT max(updated) >= now() - INTERVAL 3 DAY FROM \`$DB\`.tvmaze_shows"
assert_query "the last run left at most 1,000 shows unfetched" "
    SELECT argMax(pending_shows, built_at) <= 1000 FROM \`$DB\`.tvmaze_builds"

# The ledger against the tables: every normalised table was rebuilt by the newest run and holds
# exactly the rows that run recorded. A table missing from the newest run means the run died part
# way through the rebuild; a count that disagrees means a swap went wrong.
assert_query "every table is at the newest rebuild, with the row count the ledger recorded" "
    WITH (SELECT max(built_at) FROM \`$DB\`.tvmaze_builds) AS latest
    SELECT count() = 8 AND countIf(l.rows != p.rows) = 0
    FROM (SELECT table, rows FROM \`$DB\`.tvmaze_builds WHERE built_at = latest) AS l
    LEFT JOIN (SELECT table, sum(rows) AS rows FROM system.parts
               WHERE database = '$DB' AND active GROUP BY table) AS p USING (table)"
assert_query "tvmaze_shows has one row per live show in tvmaze_show_json" "
    SELECT (SELECT count() FROM \`$DB\`.tvmaze_shows)
         = (SELECT argMax(loaded_shows, built_at) FROM \`$DB\`.tvmaze_builds)"

# Internal consistency of the rebuild.
assert_query "tvmaze_episodes holds exactly the episodes the shows count" "
    SELECT (SELECT sum(episode_count) FROM \`$DB\`.tvmaze_shows) = (SELECT count() FROM \`$DB\`.tvmaze_episodes)"
assert_query "every episode, credit and season belongs to a loaded show" "
    SELECT (SELECT countIf(show_id NOT IN (SELECT id FROM \`$DB\`.tvmaze_shows)) FROM \`$DB\`.tvmaze_episodes) = 0
       AND (SELECT countIf(show_id NOT IN (SELECT id FROM \`$DB\`.tvmaze_shows)) FROM \`$DB\`.tvmaze_cast) = 0
       AND (SELECT countIf(show_id NOT IN (SELECT id FROM \`$DB\`.tvmaze_shows)) FROM \`$DB\`.tvmaze_seasons) = 0"
assert_query "every credited person is in tvmaze_people" "
    SELECT (SELECT countIf(person_id NOT IN (SELECT id FROM \`$DB\`.tvmaze_people)) FROM \`$DB\`.tvmaze_cast) = 0
       AND (SELECT countIf(person_id NOT IN (SELECT id FROM \`$DB\`.tvmaze_people)) FROM \`$DB\`.tvmaze_crew) = 0"
# The reason the episode list is a request of its own: if specials stopped arriving (the
# parameter ignored, the embed used by mistake), every count above would still hold.
# Specials were 0.6% of the episodes of a random 200 shows and 1.2% of the 150 oldest ids.
assert_query "specials are loaded: at least 0.3% of episodes are not regular" "
    SELECT countIf(type != 'regular') >= 0.003 * count() FROM \`$DB\`.tvmaze_episodes"
assert_query "shows have names and TVmaze URLs" "
    SELECT countIf(name = '' OR NOT startsWith(url, 'https://www.tvmaze.com/shows/')) = 0 FROM \`$DB\`.tvmaze_shows"

assert_unique tvmaze_shows id
assert_unique tvmaze_episodes id
assert_unique tvmaze_seasons id
assert_unique tvmaze_people id

monitor_finish
