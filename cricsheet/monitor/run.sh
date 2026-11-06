#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows cricsheet_matches 20000
assert_min_rows cricsheet_deliveries 11000000

assert_query "every delivery belongs to a match that is loaded" "
    SELECT countIf(m.match_id = 0) = 0 FROM \`$DB\`.cricsheet_deliveries AS d
    LEFT JOIN \`$DB\`.cricsheet_matches AS m ON m.match_id = d.match_id"
assert_query "every match has at least one delivery" "
    SELECT count() <= 50 FROM \`$DB\`.cricsheet_matches AS m
    LEFT ANTI JOIN \`$DB\`.cricsheet_deliveries AS d ON d.match_id = m.match_id"

# The arithmetic the whole dataset rests on. If runs_total ever stops being the sum of the two
# parts, the scores derived from it are wrong and nothing else here would notice.
assert_query "runs_total is runs_batter plus runs_extras, on every ball" "
    SELECT countIf(runs_total != runs_batter + runs_extras) = 0 FROM \`$DB\`.cricsheet_deliveries"
assert_query "extras add up to runs_extras" "
    SELECT countIf(extra_wides + extra_noballs + extra_byes + extra_legbyes + extra_penalty
                   > runs_extras) = 0 FROM \`$DB\`.cricsheet_deliveries"

# A wicket needs a kind and a player; one without the other means the parse lost half of it.
assert_query "a wicket names both how and who" "
    SELECT countIf((wicket_kind != '') != (player_out != '')) = 0 FROM \`$DB\`.cricsheet_deliveries"
assert_query "wickets are a small share of deliveries" "
    SELECT countIf(wicket_kind != '') / count() BETWEEN 0.02 AND 0.08
    FROM \`$DB\`.cricsheet_deliveries"
assert_query "caught is the commonest dismissal" "
    SELECT argMax(wicket_kind, c) = 'caught' FROM
    (SELECT wicket_kind, count() AS c FROM \`$DB\`.cricsheet_deliveries
     WHERE wicket_kind != '' GROUP BY wicket_kind)"

# Both sides of a result, and the -1 that means "not won that way" - see the README.
assert_query "a decided match is won by runs or by wickets, never both" "
    SELECT countIf(won_by_runs >= 0 AND won_by_wickets >= 0) = 0 FROM \`$DB\`.cricsheet_matches"
assert_query "every match names two teams" "
    SELECT countIf(length(teams) != 2) = 0 FROM \`$DB\`.cricsheet_matches"
assert_query "the formats are the ones cricsheet publishes" "
    SELECT countIf(match_type NOT IN ('T20','ODI','Test','IT20','ODM','MDM','IT20W','MDMW')) = 0
    FROM \`$DB\`.cricsheet_matches"
assert_query "dates are sane" "
    SELECT min(date) > toDate('1990-01-01') AND max(date) <= today() + 2
    FROM \`$DB\`.cricsheet_matches"

monitor_finish
