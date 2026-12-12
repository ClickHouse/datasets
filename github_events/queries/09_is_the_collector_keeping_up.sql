-- Whether the firehose collector is actually capturing the stream.
--
--     clickhouse client --database datasets --queries-file 09_is_the_collector_keeping_up.sql
--
-- The whole GH archive story is about loss nobody noticed. Fidelity degraded from early 2026 and
-- was only caught months later by users comparing table sizes (igrigorik/gharchive.org#310,
-- #312, #320). So the collector writes this table every minute, and this is the query that says
-- whether to believe the data.
--
-- `lost_ground_cycles` IS THE NUMBER THAT MATTERS. A poll that returns some events we already
-- had is a poll that missed nothing in between. A poll where EVERY event is new means the
-- 300-event window moved further than we could see since the last one, and whatever fell off the
-- end is gone - there is no cursor and no replay. The collector halves its interval whenever
-- that happens, so a persistent non-zero count means it has run out of room: either the rate
-- limit or the three-page ceiling.
--
-- `authenticated` = 0 means 60 requests an hour, which cannot keep up with anything. If this is
-- 0, that is the answer, and the fix is a token in GITHUB_TOKENS.
SELECT
    toStartOfHour(minute) AS hour,
    sum(events_new) AS captured,
    sum(overlap_events) AS overlap,
    sum(cycles) AS total_cycles,
    sum(lost_ground_cycles) AS lost_ground,
    round(100 * sum(lost_ground_cycles) / nullIf(sum(cycles), 0), 1) AS pct_cycles_losing_ground,
    sum(requests) AS requests,
    sum(responses_error) AS errors,
    min(rate_limit_remaining) AS min_quota_left,
    round(avg(interval_ms) / 1000, 1) AS avg_interval_s,
    max(deepest_page) AS deepest_page,
    min(authenticated) AS authenticated
FROM github_events_firehose
GROUP BY hour
ORDER BY hour DESC
FORMAT Chart
SETTINGS chart_y = 'total_cycles, lost_ground';
