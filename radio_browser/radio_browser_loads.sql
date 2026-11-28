-- The load ledger: one row per unit loaded, for each of the five tables.
--
--   kind = 'stations'  unit = the snapshot day           rows = stations in that day's snapshot
--   kind = 'backups'   unit = the backup file's name     rows = stations in that file
--   kind = 'changes'   unit = the run's start time       rows = versions fetched in that run
--   kind = 'clicks'    unit = the run's start time       rows = clicks fetched in that run
--   kind = 'checks'    unit = the run's start time       rows = checks fetched in that run
--
-- For stations and backups a unit is exactly a set of rows in the table, and the monitor holds the
-- two to each other day by day. For the other three a run's fetch overlaps the previous one on
-- purpose, so `rows` is what was fetched, not what was new, and the monitor checks the newest
-- timestamp and the last uuid instead. `source_count` is the source's own count where it publishes
-- one at fetch time: /json/stats' stations plus stations_broken for a snapshot, clicks_last_day for
-- a clicks run.
ATTACH TABLE datasets.radio_browser_loads UUID '93a2714c-a2ea-55b6-99e7-5f05578284c0'
(
    kind LowCardinality(String),
    unit String,
    rows UInt64,
    min_time Nullable(DateTime('UTC')),         -- the earliest timestamp in what was loaded
    max_time Nullable(DateTime('UTC')),         -- the latest
    last_uuid String,                           -- the last uuid of the last page: where the next run starts
    source_count Nullable(UInt64),
    bytes UInt64,                               -- as downloaded
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (kind, unit)
SETTINGS disk = 'datasets', refresh_parts_interval = 1800;
