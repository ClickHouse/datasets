-- How well the firehose collector is keeping up, one row a minute.
--
-- THE WHOLE GH ARCHIVE STORY IS ABOUT LOSS NOBODY NOTICED. Event fidelity degraded from early
-- 2026 and was only caught months later, by users comparing table sizes
-- (igrigorik/gharchive.org#310, #312, #320). A collector that cannot say whether it is keeping
-- up is the same trap, so this table is written by the collector itself every minute.
--
--     -- Minutes where the collector lost ground: it polled, every event it saw was new, and
--     -- therefore the 300-event window had moved past it since the previous poll.
--     SELECT toStartOfHour(minute) AS h, sum(lost_ground_cycles), sum(events_new)
--     FROM datasets.github_events_firehose GROUP BY h ORDER BY h DESC
--
-- `lost_ground_cycles` IS THE NUMBER THAT MATTERS. A poll that finds some events it already had
-- is a poll that missed nothing in between; a poll where everything is new means the window
-- moved further than we could see and events fell off the end unrecorded. The collector halves
-- its interval whenever that happens, so a steady non-zero count here means it has run out of
-- room - either the rate limit or the three-page ceiling - and the capture is incomplete.
--
-- `authenticated` = 0 means 60 requests an hour, which cannot keep up with anything. It is here
-- so that a thin day can be explained rather than guessed at.
ATTACH TABLE datasets.github_events_firehose UUID 'b00fb463-f79b-5b52-adcd-9a6e49070d21'
(
    minute DateTime,
    cycles UInt32 COMMENT 'Polling cycles in this minute',
    requests UInt32 COMMENT 'HTTP requests, including the ones that returned 304',
    responses_200 UInt32,
    responses_304 UInt32,
    responses_error UInt32 COMMENT 'Rate limiting, 5xx, timeouts',
    events_seen UInt32 COMMENT 'Events the API returned, before deduplication',
    events_new UInt32 COMMENT 'Events not already seen, which is what was inserted',
    overlap_events UInt32 COMMENT 'Events already seen - the proof that nothing fell through',
    lost_ground_cycles UInt32 COMMENT 'Cycles where every event was new; see above',
    deepest_page UInt8 COMMENT 'How far into the three pages the collector had to go',
    rate_limit_remaining UInt32,
    interval_ms UInt32 COMMENT 'The poll interval the collector settled on',
    authenticated UInt8
)
ENGINE = MergeTree
ORDER BY minute
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
