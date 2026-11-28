#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
FIRST_DAY=2014-04-27

# Eleven million plays is the estimate from one day sampled per month (2,465 a day on average over
# 4,600 days); the bound sits below it so that a shortfall of a year or so fails.
assert_min_rows abc_radio_plays 10000000
assert_min_rows abc_radio_stations 9

# The source's own count, day by day. The ledger records the API's `total` for each day, and the
# table, counted FINAL, must hold exactly that many plays on that UTC day. This is the check that
# sees a day that was never inserted, a day inserted twice under different keys, and a day whose
# rows were filed under the wrong date - and it compares the API with the table, not the loader
# with itself.
#
# Settled days only - those fetched a full day after they ended. On a day still being logged the
# count moves while the loader pages through it (the smoke test caught today at 2,670 on the
# first page and 2,671 by the last), and the next run fetches it again anyway.
assert_query "every settled day in the table holds the number of plays the API reported for it" "
    SELECT count() = 0 FROM (
        SELECT d.day, d.api_total, ifNull(p.n, 0) AS n
        FROM (SELECT day, api_total FROM \`$DB\`.abc_radio_days FINAL
              WHERE loaded_at >= toDateTime(day + 2, 'UTC')) AS d
        LEFT JOIN (SELECT toDate(played_time) AS day, count() AS n
                   FROM \`$DB\`.abc_radio_plays FINAL GROUP BY day) AS p USING (day)
        WHERE n != d.api_total)"
assert_query "no plays fall on a day the ledger does not have" "
    SELECT count() = 0 FROM \`$DB\`.abc_radio_plays
    WHERE toDate(played_time) NOT IN (SELECT day FROM \`$DB\`.abc_radio_days)"
assert_query "settled days delivered exactly the API's count" "
    SELECT countIf(rows_fetched != api_total OR rows_loaded != rows_fetched) = 0
    FROM \`$DB\`.abc_radio_days FINAL WHERE loaded_at >= toDateTime(day + 2, 'UTC')"

# No holes: every day from the first play to yesterday has a ledger row. A backfill that died
# halfway leaves exactly this shape, and every count above is satisfied by it.
assert_query "the ledger has every day from $FIRST_DAY to yesterday" "
    SELECT count() = dateDiff('day', toDate('$FIRST_DAY'), today() - 1) + 1
    FROM \`$DB\`.abc_radio_days FINAL WHERE day BETWEEN '$FIRST_DAY' AND today() - 1"
assert_query "the plays start where the API's do, on $FIRST_DAY" "
    SELECT toDate(min(played_time)) = '$FIRST_DAY' FROM \`$DB\`.abc_radio_plays"
assert_fresh abc_radio_plays played_time '2 DAY'

# The busiest day sampled holds about 3,100 plays and the API stops counting at 10,000. A day
# creeping towards the cap means the unit of work needs to shrink before a day is truncated.
assert_query "no day is near the API's 10,000-play cap" "
    SELECT max(api_total) < 8000 FROM \`$DB\`.abc_radio_days FINAL"
# A refusal that came back as an empty 200 would look like a day with no plays. Some real days may
# be empty - an outage of the logging, not of the station - but a run of them is the signature of
# being turned away, and 1% of days is far above anything a broadcaster's logging would lose.
assert_query "fewer than 1% of days are empty" "
    SELECT countIf(api_total = 0) < 0.01 * count() FROM \`$DB\`.abc_radio_days FINAL"
assert_query "every recent day has at least 1,000 plays" "
    SELECT min(api_total) >= 1000 FROM \`$DB\`.abc_radio_days FINAL
    WHERE day BETWEEN today() - 60 AND today() - 1"

assert_query "a play id is one play" "
    SELECT count() = uniqExact(play_id) FROM \`$DB\`.abc_radio_plays FINAL"
assert_query "every station in the plays is in the station list" "
    SELECT count() = 0 FROM (SELECT DISTINCT station FROM \`$DB\`.abc_radio_plays) AS p
    WHERE station NOT IN (SELECT service_id FROM \`$DB\`.abc_radio_stations)"
assert_query "every play has a recording and a title" "
    SELECT countIf(recording_id = '' OR title = '') = 0 FROM \`$DB\`.abc_radio_plays"
# The artist arrays are parallel; a length that differs means the extract has gone wrong.
assert_query "the artist arrays are parallel" "
    SELECT countIf(length(artist_names) != length(artist_ids) OR length(artist_types) != length(artist_ids)
                   OR length(artist_roles) != length(artist_ids) OR length(artist_is_australian) != length(artist_ids)) = 0
    FROM \`$DB\`.abc_radio_plays"
# Measured on 2019-07-01: 33 of 2,557 plays have no duration. Far more would mean the field moved.
assert_query "nearly every play has a duration" "
    SELECT countIf(duration IS NULL) < 0.05 * count() FROM \`$DB\`.abc_radio_plays"
# triple j has been on air for the whole history and has never had a quiet year.
assert_query "triple j has plays in every year since 2015" "
    SELECT uniqExact(toYear(played_time)) = toYear(today()) - 2015 + 1
    FROM \`$DB\`.abc_radio_plays WHERE station = 'triplej' AND played_time >= '2015-01-01'"
monitor_finish
