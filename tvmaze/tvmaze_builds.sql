-- The loader's ledger of rebuilds: one row per normalised table per run, written after its swap.
--
-- Every run first brings tvmaze_show_json up to date with TVmaze's update index and then rebuilds
-- each normalised table from it. This records what each run saw - how many shows the index
-- listed, how many were loaded, how many it could not fetch - and how many rows it put in each
-- table, which is what the monitor reconciles against the tables. (Which shows are loaded is
-- tvmaze_show_json itself: it carries each show's `updated`, and that is compared against the
-- index.)
ATTACH TABLE datasets.tvmaze_builds UUID '7b6f41da-d8ba-5836-b14f-6afe177ceb5f'
(
    built_at DateTime('UTC') COMMENT 'Start of the run; one value for all the tables it rebuilt',
    table LowCardinality(String),
    rows UInt64 COMMENT 'Rows the rebuild put in the table',
    index_shows UInt32 COMMENT 'Shows listed by https://api.tvmaze.com/updates/shows at the start of the run',
    loaded_shows UInt32 COMMENT 'Live shows in tvmaze_show_json FINAL when the rebuild ran',
    pending_shows UInt32 COMMENT 'Shows in the index still missing or out of date after the fetch: failures, or a run narrowed for testing',
    fetched_shows UInt32 COMMENT 'Shows this run fetched',
    deleted_shows UInt32 COMMENT 'Shows this run tombstoned: gone from the index, 404, or merged'
)
ENGINE = MergeTree
ORDER BY (built_at, table)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
