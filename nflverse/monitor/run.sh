#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows nflverse_plays 1200000

assert_query "the record starts in 1999 and reaches this season or last" "
    SELECT min(season) = 1999 AND max(season) >= toYear(today()) - 1 FROM \`$DB\`.nflverse_plays"
assert_query "every season from 1999 is present" "
    SELECT count() >= toYear(today()) - 1999 FROM
    (SELECT DISTINCT season FROM \`$DB\`.nflverse_plays)"
# A finished season is about 45,000 plays. A season loaded twice would be about 90,000, which is
# what the replace-rather-than-append in nflverse_season exists to prevent.
assert_query "no season has been loaded twice" "
    SELECT countIf(c > 60000) = 0 FROM
    (SELECT season, count() AS c FROM \`$DB\`.nflverse_plays
     WHERE season < toYear(today()) GROUP BY season)"
assert_query "a finished season is a full season" "
    SELECT countIf(c < 38000) = 0 FROM
    (SELECT season, count() AS c FROM \`$DB\`.nflverse_plays
     WHERE season < toYear(today()) GROUP BY season)"

# epa and wp are a model's output and are null where it does not apply - see the README. Both
# all-null and none-null would mean the column stopped being what it is.
assert_query "epa and wp are mostly present and partly null" "
    SELECT countIf(epa IS NULL) / count() BETWEEN 0.001 AND 0.3
       AND countIf(wp IS NULL) / count() BETWEEN 0.001 AND 0.3
    FROM \`$DB\`.nflverse_plays"
assert_query "win probability is a probability" "
    SELECT countIf(wp < 0 OR wp > 1) = 0 FROM \`$DB\`.nflverse_plays WHERE wp IS NOT NULL"
assert_query "expected points added is centred near zero" "
    SELECT abs(avg(epa)) < 0.05 FROM \`$DB\`.nflverse_plays WHERE epa IS NOT NULL"
assert_query "passing and running are most of the plays" "
    SELECT countIf(play_type IN ('pass','run')) / count() BETWEEN 0.5 AND 0.85
    FROM \`$DB\`.nflverse_plays"
assert_query "every play belongs to a game and a quarter" "
    SELECT countIf(game_id = '') = 0 AND countIf(qtr = 0) = 0 FROM \`$DB\`.nflverse_plays"

monitor_finish
