#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

assert_fresh github_events file_time '4 HOUR'
assert_no_gaps github_events file_time HOUR "$(sql_scalar "toStartOfHour(now() - INTERVAL 30 DAY)")"
assert_min_rows github_events 1000000

# The ledger has to account for every hour in the table, and for the same number of rows. This is
# the check that catches a half-undone hour after an OpenDigger top-up: drop_parts_of removes the
# old parts and ghe_load_hour writes the new ledger row, so a crash between the two shows up here.
assert_query "the ledger covers every hour in the table" "
    SELECT count() = 0 FROM (
        SELECT file_time FROM \`$DB\`.github_events WHERE file_time >= now() - INTERVAL 30 DAY GROUP BY file_time
    ) AS t LEFT ANTI JOIN (
        SELECT file_time FROM \`$DB\`.github_events_hours FINAL
    ) AS l USING (file_time)"
assert_query "the ledger agrees with the table on how many events each hour has" "
    SELECT count() = 0 FROM (
        SELECT l.file_time AS ft, l.merged_events AS claimed, count() AS actual
        FROM \`$DB\`.github_events AS e
        INNER JOIN (SELECT file_time, merged_events FROM \`$DB\`.github_events_hours FINAL
                    WHERE file_time >= now() - INTERVAL 7 DAY) AS l ON l.file_time = e.file_time
        GROUP BY l.file_time, l.merged_events HAVING claimed != actual)"

# THE MERGE'S OWN INVARIANT. Deduplication is by event id within the hour, so inside one hour an
# id may not repeat. (Across hours it still can, because an archive files an event by when it
# collected it, not by created_at - that is measured separately below rather than asserted.)
assert_query "no event id is duplicated within an hour" "
    SELECT count() = 0 FROM (
        SELECT file_time, id FROM \`$DB\`.github_events
        WHERE file_time >= now() - INTERVAL 7 DAY AND id > 0
        GROUP BY file_time, id HAVING count() > 1)"
assert_query "source is only ever one of the three values the loader writes" "
    SELECT count() = 0 FROM \`$DB\`.github_events
    WHERE file_time >= now() - INTERVAL 30 DAY AND source NOT IN ('gharchive', 'opendigger', 'none')"
assert_query "no OpenDigger rows exist before OpenDigger did" "
    SELECT count() = 0 FROM \`$DB\`.github_events
    WHERE source = 'opendigger' AND file_time < toDateTime('$GHE_OD_FROM')"

# Events have carried an id since 2015. If this starts failing, the extraction has drifted.
assert_query "every event since 2015 has an id" "
    SELECT countIf(id = 0 AND event_type != 'Event') = 0 FROM \`$DB\`.github_events
    WHERE file_time >= now() - INTERVAL 7 DAY"
assert_query "the entity ids are populated, not silently defaulted" "
    SELECT countIf(actor_id = 0) = 0 AND countIf(repo_id = 0) = 0
    FROM (SELECT actor_id, repo_id FROM \`$DB\`.github_events
          WHERE file_time >= now() - INTERVAL 1 DAY LIMIT 100000)"

# A new GitHub verb is mapped to the fallback member rather than failing the insert, which means
# it would otherwise be invisible. Issues and pull requests always carry an action, so a rising
# count of 'none' on those is exactly what an unmapped verb looks like.
assert_query "the action enum still covers what GitHub is sending" "
    SELECT count() = 0 OR countIf(action = 'none') / count() < 0.01 FROM \`$DB\`.github_events
    WHERE file_time >= now() - INTERVAL 1 DAY AND event_type IN ('IssuesEvent', 'PullRequestEvent')"

# Volume. The point of the second archive is that GH Archive alone is no longer plausible: in
# October 2026 it was serving about a thirtieth of the events OpenDigger saw.
assert_query "recent hours have plausible volume (> 50 k events/hour)" "
    SELECT min(c) > 50000 FROM (
        SELECT file_time, count() AS c FROM \`$DB\`.github_events
        WHERE file_time >= now() - INTERVAL 2 DAY AND file_time < now() - INTERVAL 3 HOUR
        GROUP BY file_time)"

# Not an assertion - a measurement, logged every run, because the whole reason this dataset reads
# two archives is that the answer changes month to month.
log "GH Archive shortfall, last 7 days: $(ch_query "
    SELECT if(count() = 0, 'no merged hours yet',
        concat(toString(round(100 * countIf(source = 'opendigger') / count(), 1)), '% of events came only from OpenDigger'))
    FROM \`$DB\`.github_events
    WHERE file_time >= now() - INTERVAL 7 DAY AND file_time >= toDateTime('$GHE_OD_FROM')")"
log "hours still waiting for OpenDigger: $(ch_query "
    SELECT count() FROM \`$DB\`.github_events_hours FINAL WHERE opendigger_pending = 1")"
log "event ids seen in more than one hour, last 7 days: $(ch_query "
    SELECT count() FROM (SELECT id FROM \`$DB\`.github_events
        WHERE file_time >= now() - INTERVAL 7 DAY AND id > 0
        GROUP BY id HAVING uniqExact(file_time) > 1)")"

monitor_finish
