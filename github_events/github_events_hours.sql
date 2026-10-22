-- One row per hour of GitHub history: what each archive had, and what the merge kept.
--
-- The ledger behind [github_events](../github_events/), and the reason that table can be trusted
-- after GH Archive started losing events. Every hour loaded is recorded here with the number of
-- events each source offered, how many they had in common, and how many survived deduplication.
--
--     -- How much of each hour only OpenDigger saw.
--     SELECT file_time, gharchive_events, opendigger_events,
--            opendigger_events - overlap_events AS only_opendigger
--     FROM datasets.github_events_hours
--     WHERE sources = ['gharchive', 'opendigger'] ORDER BY file_time DESC
--
-- `sources` IS WHAT THE HOUR WAS ACTUALLY BUILT FROM, not what exists in the world. OpenDigger
-- is served from a single machine capped at 5 Mbit/s shared between all its users, which
-- measured 2.7-3.3 KB/s from here, so an hourly file of a few hundred megabytes cannot always be
-- fetched inside a sensible budget. When it cannot, the hour is loaded from GH Archive alone and
-- `sources` says so; `opendigger_pending` then marks it for a later top-up. An hour is never
-- silently half-merged.
--
-- `insert_query_id` IS HOW AN HOUR IS REDONE. github_events is not partitioned, so there is no
-- DROP PARTITION to undo a bad or incomplete hour; the parts one insert created are removed by
-- name from system.part_log instead, which is what drop_parts_of does and what the OpenDigger
-- top-up uses before re-inserting the merged hour.
ATTACH TABLE datasets.github_events_hours UUID '27ecb429-e89e-54ad-ad23-2a591a719539'
(
    file_time DateTime,
    -- Sorted, so ['gharchive'] and ['gharchive','opendigger'] are the two values to expect.
    sources Array(LowCardinality(String)),
    gharchive_events UInt64,
    opendigger_events UInt64,
    -- Events both archives had, by event id. gharchive_events + opendigger_events -
    -- overlap_events = merged_events whenever both were read.
    overlap_events UInt64,
    merged_events UInt64 COMMENT 'Rows actually inserted into github_events for this hour',
    -- Set when GH Archive was used alone and OpenDigger should still be tried for this hour.
    opendigger_pending UInt8,
    gharchive_bytes UInt64,
    opendigger_bytes UInt64,
    insert_query_id String,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
-- Replacing, because an hour topped up from OpenDigger later is the same hour reconsidered, not
-- a second one: the top-up rewrites its ledger row rather than adding to it.
ORDER BY file_time
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
