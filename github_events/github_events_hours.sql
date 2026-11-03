-- One row per hour the hourly archive was loaded for, and how much of it was new.
--
-- The ledger behind the GH Archive half of [github_events](../github_events/). The firehose half
-- keeps its own health in [github_events_firehose](../github_events/); this is about the files.
--
--     -- Hours where the archive had almost nothing the collector had not already caught.
--     SELECT file_time, gharchive_events, gharchive_new_events
--     FROM datasets.github_events_hours FINAL ORDER BY file_time DESC LIMIT 48
--
-- `gharchive_new_events` IS THE INTERESTING COLUMN, and it is a measurement rather than
-- bookkeeping. The archive is loaded after the fact, so for any hour the collector was running,
-- whatever the file contains that the collector did not already have is exactly what the
-- firehose missed - and whatever the collector had that the file does not is what GH Archive
-- missed. For hours before the collector existed it is simply the whole file.
--
-- `insert_query_id` IS HOW AN HOUR IS REDONE. github_events is not partitioned, so there is no
-- DROP PARTITION to undo a bad hour; the parts one insert created are removed by name from
-- system.part_log instead, which is what drop_parts_of does.
ATTACH TABLE datasets.github_events_hours UUID '27ecb429-e89e-54ad-ad23-2a591a719539'
(
    file_time DateTime,
    gharchive_events UInt64 COMMENT 'Events in the hourly file',
    gharchive_new_events UInt64 COMMENT 'Of those, the ones not already in the table',
    gharchive_bytes UInt64,
    insert_query_id String,
    -- Which archive the hour came from: 'gharchive' or 'opendigger'. It is here so the catchup
    -- can tell an hour that is done from an hour that is merely recorded: GH Archive has been
    -- serving about 2% of the events since early 2026, so an hour loaded from it that Open
    -- Digger now covers is re-read from Open Digger, and the dedup on event id adds only what
    -- was missing. Rows written before this column existed read as '' and are treated as
    -- gharchive, which is what they were.
    source LowCardinality(String),
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
-- Replacing, because an hour reloaded is the same hour reconsidered, not a second one.
ORDER BY file_time
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
