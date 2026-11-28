#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
L="\`$DB\`.radio_browser_loads FINAL"
S="\`$DB\`.radio_browser_stations"

assert_min_rows radio_browser_stations 50000
assert_min_rows radio_browser_backups 40000
assert_min_rows radio_browser_changes 100000
assert_min_rows radio_browser_clicks 100000
assert_min_rows radio_browser_checks 50000

# Against the source's own count. /json/stats is fetched immediately before each snapshot and its
# stations + stations_broken recorded in the ledger; the snapshot must be within a few percent of
# it, or the list came back truncated and a whole day of the time series is short.
assert_query "the latest snapshot holds what /json/stats counted when it was taken" "
    SELECT abs(toInt64(rows) - toInt64(source_count)) / source_count < 0.03
    FROM $L WHERE kind = 'stations' AND source_count IS NOT NULL ORDER BY unit DESC LIMIT 1"
# And against the server as it is now, so that a snapshot that is stale as well as short shows.
stats="$(curl -fsS --max-time 60 -A 'ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)' \
         https://de1.api.radio-browser.info/json/stats 2>/dev/null \
         | python3 -I -c 'import json,sys; s=json.load(sys.stdin); print(int(s["stations"]) + int(s["stations_broken"]))' 2>/dev/null || true)"
if [ -n "$stats" ]; then
    assert_query "the latest snapshot is within 5% of the directory's size today ($stats)" "
        SELECT abs(count() - $stats) / $stats < 0.05 FROM $S WHERE snapshot_date = (SELECT max(snapshot_date) FROM $S)"
else
    warn "could not reach /json/stats; the live count check was skipped"
fi

# Two independent counters, day by day: query_log's written_rows in the ledger, count() in the
# table. Every snapshot day and every backup file is exactly the rows its ledger row says.
assert_query "every snapshot day holds what the ledger says was loaded" "
    SELECT count() = 0 FROM (
        SELECT snapshot_date, count() AS n FROM $S GROUP BY snapshot_date) AS t
    FULL OUTER JOIN (SELECT toDate(unit) AS snapshot_date, rows FROM $L WHERE kind = 'stations') AS l
    USING snapshot_date
    WHERE t.n != l.rows"
assert_query "every backup file holds what the ledger says was loaded" "
    SELECT count() = 0 FROM (
        SELECT 'radiobrowser_stations_' || formatDateTime(backup_time, '%Y%m%d_%H%i%S', 'UTC') || '.json.gz' AS unit, count() AS n
        FROM \`$DB\`.radio_browser_backups GROUP BY backup_time) AS t
    FULL OUTER JOIN (SELECT unit, rows FROM $L WHERE kind = 'backups') AS l USING unit
    WHERE t.n != l.rows"
assert_unique radio_browser_stations "snapshot_date, stationuuid"
assert_unique radio_browser_backups "backup_time, stationuuid"
# The three logs are Replacing on their uuid and every run overlaps the one before, so before a
# merge there are duplicates by design. FINAL is the honest count; the cheap one would page.
for t in clicks:clickuuid changes:changeuuid checks:checkuuid; do
    assert_query "radio_browser_${t%%:*}: one row per ${t#*:} after FINAL" "
        SELECT max(c) = 1 FROM (SELECT count() AS c FROM \`$DB\`.radio_browser_${t%%:*} FINAL GROUP BY ${t#*:}
                                SETTINGS max_bytes_before_external_group_by = 3000000000)"
done
# The cursor each run resumes from is a row this table actually holds - a run that recorded a
# cursor and lost its insert would otherwise resume past rows that were never loaded.
for t in clicks:clickuuid changes:changeuuid; do
    assert_query "the last ${t%%:*} cursor is in radio_browser_${t%%:*}" "
        SELECT toUUID(argMax(last_uuid, loaded_at)) IN (SELECT ${t#*:} FROM \`$DB\`.radio_browser_${t%%:*})
        FROM $L WHERE kind = '${t%%:*}' AND last_uuid != ''"
done
assert_query "the newest click is the one the ledger recorded" "
    SELECT (SELECT max(click_time) FROM \`$DB\`.radio_browser_clicks)
         = (SELECT max(max_time) FROM $L WHERE kind = 'clicks')"

# Clicks against the source's own count: /json/stats' clicks_last_day, recorded at the start of
# each clicks run, against the clicks this table holds for the 24 hours before that run. Taken from
# the run before last, so that the window is one this table has seen the whole of.
assert_query "clicks in a day match the server's clicks_last_day" "
    WITH (SELECT (loaded_at, source_count) FROM $L
          WHERE kind = 'clicks' AND source_count IS NOT NULL AND loaded_at < now() - INTERVAL 6 HOUR
            AND loaded_at > (SELECT min(click_time) FROM \`$DB\`.radio_browser_clicks) + INTERVAL 1 DAY
          ORDER BY loaded_at DESC LIMIT 1) AS r
    SELECT r.2 IS NULL OR abs(count() - r.2) / r.2 < 0.1
    FROM \`$DB\`.radio_browser_clicks FINAL
    WHERE click_time > r.1 - INTERVAL 1 DAY AND click_time <= r.1"
# Clicks are deleted after a day, so a run missed for more than a day is a hole that cannot be
# filled. Hours with no clicks at all do not happen: the quietest hour of 2026-11-28 had 5,846.
since="$(ch_query "SELECT toStartOfHour(min(click_time)) + INTERVAL 1 HOUR FROM \`$DB\`.radio_browser_clicks" 2>/dev/null || true)"
[ -z "$since" ] || assert_no_gaps radio_browser_clicks click_time HOUR "$since"

# Shape of the snapshot, from 2026-11-28. Wide bounds: they catch a field the API renamed (which
# would load as NULL or zero in every row, silently), not a day on which the numbers moved.
assert_query "nearly every station passed its last check" "
    SELECT countIf(lastcheckok = 1) / count() > 0.9 FROM $S WHERE snapshot_date = (SELECT max(snapshot_date) FROM $S)"
assert_query "every station has been checked" "
    SELECT countIf(lastchecktime IS NULL) / count() < 0.01 FROM $S WHERE snapshot_date = (SELECT max(snapshot_date) FROM $S)"
assert_query "nearly every station has a country and a codec" "
    SELECT countIf(countrycode = '') / count() < 0.1 AND countIf(codec = '') / count() < 0.1
    FROM $S WHERE snapshot_date = (SELECT max(snapshot_date) FROM $S)"
assert_query "votes and clicks are there" "
    SELECT countIf(votes > 0) / count() > 0.2 AND sum(clickcount) > 50000
    FROM $S WHERE snapshot_date = (SELECT max(snapshot_date) FROM $S)"
assert_query "votes never go down from one day to the next" "
    SELECT count() = 0 OR countIf(d < 0) / count() < 0.001 FROM (
        SELECT stationuuid, votes - lagInFrame(votes) OVER (PARTITION BY stationuuid ORDER BY snapshot_date
               ROWS BETWEEN 1 PRECEDING AND CURRENT ROW) AS d, row_number() OVER (PARTITION BY stationuuid ORDER BY snapshot_date) AS rn
        FROM $S WHERE snapshot_date >= today() - 14) WHERE rn > 1"
assert_query "the backup files are about the size of the directory" "
    SELECT min(c) > 40000 AND max(c) < 80000 FROM (SELECT count() AS c FROM \`$DB\`.radio_browser_backups GROUP BY backup_time)"
assert_query "every current station has at least one version in the change log" "
    SELECT countIf(stationuuid NOT IN (SELECT stationuuid FROM \`$DB\`.radio_browser_changes)) / count() < 0.01
    FROM $S WHERE snapshot_date = (SELECT max(snapshot_date) FROM $S)"
assert_query "nearly every check reached a stream" "
    SELECT countIf(ok = 1) / count() > 0.8 FROM \`$DB\`.radio_browser_checks WHERE check_time >= now() - INTERVAL 14 DAY"

# Freshness. The snapshot and backups are daily, clicks every six hours; the checks come in
# sweeps but a thousand or so arrive even on the days between them.
assert_fresh radio_browser_stations snapshot_date '2 DAY'
assert_fresh radio_browser_backups backup_time '3 DAY'
assert_fresh radio_browser_clicks click_time '13 HOUR'
assert_fresh radio_browser_checks check_time '3 DAY'
assert_query "the change log was read within the last day" "
    SELECT max(loaded_at) >= now() - INTERVAL 1 DAY FROM $L WHERE kind = 'changes'"
monitor_finish
