#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

P="\`$DB\`.kexp_plays FINAL"

# Three million plays was the estimate on 2026-11-28 (ids run from 1 to 3.74 million and are mostly
# dense); this bound is there to catch a table that is a fraction of that.
assert_query "kexp_plays holds at least 2.5 million plays" "SELECT count() >= 2500000 FROM $P"

# Every month from the first to the current one has a ledger row. The ledger is what the loader
# skips on, so a month missing from it is a month nobody will load unless this says so.
assert_query "every month since $KEXP_FIRST_MONTH is in the ledger" "
    SELECT count() = dateDiff('month', toDate('$KEXP_FIRST_MONTH-01'), toStartOfMonth(today())) + 1
    FROM \`$DB\`.kexp_plays_months FINAL
    WHERE month BETWEEN toDate('$KEXP_FIRST_MONTH-01') AND toStartOfMonth(today())"

# The reconciliation. The ledger's count is what the API returned for the month, measured by the
# loader; the table's is counted here, FINAL, by the same UTC month. They differ when an insert
# wrote less than it was given, when a reload left a play behind that the API no longer has, or
# when a play's airdate was edited across a month boundary and the month it left has not been
# reloaded - the last of which the next reload fixes on its own.
assert_query "every month holds exactly the plays its ledger row counted" "
    SELECT count() = 0 FROM (
        SELECT l.month, l.plays, ifNull(t.c, 0) AS c
        FROM (SELECT month, plays FROM \`$DB\`.kexp_plays_months FINAL) AS l
        LEFT JOIN (SELECT toStartOfMonth(toTimeZone(airdate, 'UTC')) AS month, count() AS c
                   FROM $P GROUP BY month) AS t USING (month)
        WHERE l.plays != ifNull(t.c, 0))"
# And nothing outside the ledger's months: a play the table has in a month the ledger has never
# loaded came from somewhere else.
assert_query "no play lies outside a ledger month" "
    SELECT count() = 0 FROM $P
    WHERE toStartOfMonth(toTimeZone(airdate, 'UTC'))
          NOT IN (SELECT month FROM \`$DB\`.kexp_plays_months FINAL)"

# Against the source itself. The plays endpoint gives no count to compare with, so ask it about
# twenty ids chosen at random across the id range, one request each: a play it has must be in the
# table, and one it answers 404 for must not. Two misses in twenty allow for a play deleted or
# added since the last reload; a block, a parser that drops rows, or a backfill that stopped would
# miss far more than that.
kexp_spot_check() {
    local lo hi id one have miss=0 asked=0 recent
    read -r lo hi < <(ch_query "SELECT min(id), max(id) FROM $P")
    [ -n "$hi" ] && [ "$hi" -gt "$lo" ] || { echo "empty"; return; }
    for id in $(shuf -i "$lo-$hi" -n 20); do
        one="$(python3 -I "$DATASET_DIR/fetch.py" play "$id")" || { echo "the API would not answer"; return; }
        asked=$((asked + 1))
        have="$(ch_query "SELECT count() FROM $P WHERE id = $id")"
        if [ "$one" = 404 ]; then
            [ "$have" = 0 ] || miss=$((miss + 1))
        else
            # A play that aired since the last update cannot be expected yet.
            recent="$(jq -r .airdate <<<"$one" | xargs -I{} date -u -d {} +%s)"
            [ "$recent" -gt "$(( $(date +%s) - 2 * 86400 ))" ] && continue
            [ "$have" = 1 ] || miss=$((miss + 1))
        fi
    done
    echo "$miss"
}
spot="$(kexp_spot_check)"
assert_query "20 random play ids agree with the API ($spot disagreed)" "SELECT '$spot' IN ('0', '1', '2')"

# Shape. KEXP has logged a song and its artist on every trackplay since the start.
assert_query "trackplays have an artist" "
    SELECT countIf(artist = '') / count() < 0.01 FROM $P WHERE play_type = 'trackplay'"
assert_query "plays are trackplays or airbreaks" "
    SELECT countIf(play_type IN ('trackplay', 'airbreak')) / count() > 0.99 FROM $P"
# The MusicBrainz ids are the reason to join this with the musicbrainz dataset. About three
# quarters of recent trackplays carry a recording id (2026-11-28); a parse that silently produced
# NULLs would take that to zero.
assert_query "most trackplays since 2022 have a MusicBrainz recording id" "
    SELECT countIf(recording_id IS NOT NULL) / count() > 0.5
    FROM $P WHERE play_type = 'trackplay' AND airdate >= '2022-01-01'"
assert_query "airdates run from 2001 to now" "
    SELECT min(airdate) >= toDateTime64('$KEXP_FIRST_MONTH-01 00:00:00', 6, 'UTC')
       AND max(airdate) <= now() + INTERVAL 1 DAY FROM $P"
# KEXP is on the air around the clock; a day without plays in the table is a day the update missed.
assert_query "kexp_plays is fresh (a play within two days)" "
    SELECT max(airdate) >= now() - INTERVAL 2 DAY FROM $P"

# The small tables: each equals what its ledger row says was loaded, and that was at least the
# API's own count at the time.
for e in shows hosts programs timeslots; do
    assert_query "kexp_$e holds what its ledger row loaded, and at least the API's count" "
        SELECT (SELECT count() FROM \`$DB\`.kexp_$e) = rows_loaded AND rows_loaded >= source_count
        FROM \`$DB\`.kexp_lists FINAL WHERE endpoint = '$e'"
done
assert_query "the small tables were rebuilt within two days" "
    SELECT count() = 4 AND min(loaded_at) >= now() - INTERVAL 2 DAY FROM \`$DB\`.kexp_lists FINAL"
assert_query "kexp_shows has 60,000+ shows" "SELECT count() >= 60000 FROM \`$DB\`.kexp_shows"
assert_unique kexp_shows id
# And plays point at shows that exist. Measured, not assumed: if KEXP ever deletes shows that
# still have plays, this is where it shows up.
assert_query "the show of nearly every play is in kexp_shows" "
    SELECT countIf(show_id NOT IN (SELECT id FROM \`$DB\`.kexp_shows)) / count() < 0.001 FROM $P"
monitor_finish
