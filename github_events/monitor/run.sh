#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

assert_fresh github_events file_time '4 HOUR'
assert_no_gaps github_events file_time HOUR "$(sql_scalar "toStartOfHour(now() - INTERVAL 30 DAY)")"
assert_min_rows github_events 1000000

# The ledger has to account for every hour in the table, and for the same number of rows. This is
# the check that catches a half-undone hour: drop_parts_of removes the parts and ghe_load_hour
# writes the ledger row, so a crash between the two shows up here.
# The ledger is the ARCHIVE's ledger, so it covers every hour that has archive rows - not every
# hour in the table. The collector writes hours the archive has not reached yet, which is the
# normal state of a dataset whose present is collected and whose past is backfilled.
assert_query "the ledger covers every hour the archive loaded" "
    SELECT count() = 0 FROM (
        SELECT file_time FROM \`$DB\`.github_events
        WHERE source = 'gharchive' AND file_time >= now() - INTERVAL 30 DAY GROUP BY file_time
    ) AS t LEFT ANTI JOIN (
        SELECT file_time FROM \`$DB\`.github_events_hours FINAL
    ) AS l USING (file_time)"
# The archive ledger cannot be checked against the table's row count any more - the collector
# adds rows to an hour after the archive loader has recorded it, which is the point. What it can
# be checked for is that it never claims more new events than the file held.
assert_query "the ledger never claims more new events than the file had" "
    SELECT countIf(gharchive_new_events > gharchive_events) = 0
    FROM \`$DB\`.github_events_hours FINAL"

# The merge's own invariant. Deduplication is by event id within the hour, so inside one hour an
# id may not repeat. (Across hours it still can, because an archive files an event by when it
# collected it, not by created_at - that is measured separately below rather than asserted.)
# GH archive publishes the same event twice sometimes - a known quirk of theirs
# (igrigorik/gharchive.org#296). The loader now deduplicates within the file as well as against
# the table, but 149 such rows were loaded before it did, spread over 25 hours between
# 2026-09-01 and 2026-10-16. They are 0.0000002% of the table and removing them would mean a
# mutation across seventy-six million rows on object storage, which is out of all proportion to
# the harm. So the bound is absolute rather than zero: a regression in the deduplication would
# be thousands of rows an hour, not a hundred in two months.
#
# The last seven days only. Over the whole table this grouped every row, and once the history
# load had put 4.7 billion rows there the check ran for fifteen hours (2026-12-24), holding the
# monitor lock and 3 GiB of a writer that was out of memory. Seven days is what the daemon is
# still writing to; the history months are deduplicated as they load (LIMIT 1 BY file_time, id).
assert_query "event ids are not duplicated within an hour in the last seven days" "
    SELECT sum(c - 1) <= 149 FROM (
        SELECT count() AS c FROM \`$DB\`.github_events
        WHERE id > 0 AND file_time >= now() - INTERVAL 7 DAY GROUP BY file_time, id HAVING c > 1
        SETTINGS max_bytes_before_external_group_by = 3000000000,
                 optimize_aggregation_in_order = 1)"
# Across hours too. An archive files an event by when it was collected and the collector by when
# it was created, and until 2026-12-23 the archive's anti-join only looked at its own hour, so a
# delayed event both had went in twice (removed by github_events/dedup). Read from the recent-ids
# table, which holds every insert's ids for ten days and is ordered by id, rather than by grouping
# days of github_events on R2. One id under two different hours is a cross-hour copy; the same
# hour twice is the check above. Not zero: a collector restart can re-insert what is in the
# 300-event window at that moment if those events are older than the three hours it seeds from.
assert_query "event ids are not duplicated across hours in the last three days" "
    SELECT count() <= 10000 FROM (
        SELECT id FROM \`${GHE_WORK_DB:-github_events_work}\`.ids
        WHERE file_time >= now() - INTERVAL 3 DAY
        GROUP BY id HAVING uniqExact(file_time) > 1)"
assert_query "source is only ever one of the four values the loaders write" "
    SELECT count() = 0 FROM \`$DB\`.github_events
    WHERE file_time >= now() - INTERVAL 30 DAY AND source NOT IN ('gharchive', 'opendigger', 'firehose', 'none')"

# Deletion requests (see "Deletion requests" in lib.sh). Three checks, because each catches a
# different way of failing: an entry merged but never synced into the table means the inserts are
# not filtering it; the table is what the inserts filter against; and rows still in github_events
# mean the purge has not been run since the entry was added, or an insert path bypassed the filter.
# The last one reads three columns of the whole table - minutes, which a daily check can afford.
ghe_check_deletion_lists
assert_query "every entry of deleted_actors.tsv is in deleted_actors" "
    SELECT count() = 0 FROM values('c1 String', $(ghe_deletion_list actors | sed "s/.*/('&')/" | paste -sd, - | grep . || echo "('')"))
    WHERE c1 != '' AND lower(c1) NOT IN (SELECT lower(login) FROM \`$DB\`.deleted_actors)"
assert_query "every entry of deleted_repos.tsv is in deleted_repos" "
    SELECT count() = 0 FROM values('c1 String', $(ghe_deletion_list repos | sed "s/.*/('&')/" | paste -sd, - | grep . || echo "('')"))
    WHERE c1 != '' AND lower(c1) NOT IN (SELECT lower(name) FROM \`$DB\`.deleted_repos)"
assert_query "no events of deleted actors or repositories remain (run github_events/purge if this fails)" "
    SELECT count() = 0 FROM \`$DB\`.github_events WHERE $(ghe_deleted_match)"

# Events have carried an id since 2015. If this starts failing, the extraction has drifted.
assert_query "every event since 2015 has an id" "
    SELECT countIf(id = 0 AND event_type != 'Event') = 0 FROM \`$DB\`.github_events
    WHERE file_time >= now() - INTERVAL 7 DAY"
# An id may be missing only where GitHub sent no entity at all. About 0.25% of ForkEvents arrive
# with "repo":{} - every source alike, steady since at least 2026-12-15, the fork's own forkee
# intact (some of them private) - so those rows have neither repo_name nor repo_id, and a check
# for any repo_id = 0 failed on whichever day its sample of 100,000 happened to include one.
# What extraction drift looks like is a name without its id, so that is what is asserted.
assert_query "the entity ids are populated, not silently defaulted" "
    SELECT countIf(actor_id = 0 AND actor_login != '') = 0 AND countIf(repo_id = 0 AND repo_name != '') = 0
    FROM (SELECT actor_id, actor_login, repo_id, repo_name FROM \`$DB\`.github_events
          WHERE file_time >= now() - INTERVAL 1 DAY LIMIT 100000)"

# A new GitHub verb is mapped to the fallback member rather than failing the insert, which means
# it would otherwise be invisible. Issues and pull requests always carry an action, so a rising
# count of 'none' on those is exactly what an unmapped verb looks like.
assert_query "the action enum still covers what GitHub is sending" "
    SELECT count() = 0 OR countIf(action = 'none') / count() < 0.01 FROM \`$DB\`.github_events
    WHERE file_time >= now() - INTERVAL 1 DAY AND event_type IN ('IssuesEvent', 'PullRequestEvent')"

# Volume. The point of collecting the firehose is that GH Archive alone is no longer plausible:
# in October 2026 its hourly files held a small fraction of the events GitHub actually emitted.
assert_query "recent hours have plausible volume (> 50 k events/hour)" "
    SELECT min(c) > 50000 FROM (
        SELECT file_time, count() AS c FROM \`$DB\`.github_events
        WHERE file_time >= now() - INTERVAL 2 DAY AND file_time < now() - INTERVAL 3 HOUR
        GROUP BY file_time)"

# Not an assertion - a measurement, logged every run, because the whole reason this dataset reads
# two archives is that the answer changes month to month.
log "firehose share, last 24 hours: $(ch_query "
    SELECT if(count() = 0, 'no rows',
        concat(toString(round(100 * countIf(source = 'firehose') / count(), 1)), '% of events came from the collector'))
    FROM \`$DB\`.github_events WHERE file_time >= now() - INTERVAL 1 DAY")"
log "collector health, last hour: $(ch_query "
    SELECT if(count() = 0, 'the collector has not reported - is firehose/run.sh running?',
        concat(toString(sum(events_new)), ' events, ', toString(sum(lost_ground_cycles)),
               ' cycles that lost ground, ', if(max(authenticated) = 1, 'authenticated', 'UNAUTHENTICATED')))
    FROM \`$DB\`.github_events_firehose WHERE minute >= now() - INTERVAL 1 HOUR")"
log "event ids seen in more than one hour, last 7 days: $(ch_query "
    SELECT count() FROM (SELECT id FROM \`$DB\`.github_events
        WHERE file_time >= now() - INTERVAL 7 DAY AND id > 0
        GROUP BY id HAVING uniqExact(file_time) > 1)")"

# The collector's own health. These are warnings about capture, not about the table, and they
# are the checks the whole GH Archive saga went without for months.
assert_query "the collector reported in the last hour" "
    SELECT count() > 0 FROM \`$DB\`.github_events_firehose WHERE minute >= now() - INTERVAL 1 HOUR"
assert_query "the collector is authenticated" "
    SELECT min(authenticated) = 1 FROM \`$DB\`.github_events_firehose
    WHERE minute >= now() - INTERVAL 1 HOUR"
# A sweep that finds events it already had is a sweep that missed nothing in between, and a
# sweep that shares nothing with the one before it is a hole that cannot be filled - the endpoint
# offers the last 300 events and no way back.
#
# The bound is 0.2 and that is not a design target, it is the ceiling the credentials impose.
# Measured 2026-11-22: a sweep every 2.1s, which is as often as 5,540 requests an hour affords,
# leaves about 250 of the 300-event window to the stream and 50 as margin, and roughly one sweep
# in seven finds the margin gone. Ten tokens honoured at 5,000 would put this near zero; nine of
# ours are held to 60. Above 0.2 something has actually broken - a credential lost, the archive
# pass starving the collector - rather than the known shortfall.
assert_query "the collector is keeping up with the firehose" "
    SELECT sum(cycles) = 0 OR sum(lost_ground_cycles) / sum(cycles) < 0.2
    FROM \`$DB\`.github_events_firehose WHERE minute >= now() - INTERVAL 1 HOUR"
# The margin, as a number rather than a pass. Overlap is what is left of the 300-event window
# after the stream has moved on between sweeps: at 20% there is room for GitHub to get busier,
# at 2% the next spike is lost events. It is logged rather than asserted because the credentials
# available set a ceiling on it that no amount of alerting will raise.
log "collector margin, last hour: $(ch_query "
    SELECT if(sum(events_seen) = 0, 'no sweeps',
        concat(toString(round(100 * sum(overlap_events) / sum(events_seen), 1)),
               '% of each sweep was already seen'))
    FROM \`$DB\`.github_events_firehose WHERE minute >= now() - INTERVAL 1 HOUR")"
assert_query "the collector has quota left" "
    SELECT min(rate_limit_remaining) > 0 FROM \`$DB\`.github_events_firehose
    WHERE minute >= now() - INTERVAL 1 HOUR"

monitor_finish
