-- When every table last received rows, and how big it is: an hourly snapshot, appended by
-- lib/record-stats.sh on the writer.
--
-- Published beside datasets.monitoring and for the same reason - so that anyone who attaches the
-- collection can tell how current it is, without access to the writer. A reader cannot work it
-- out for itself. Its system.tables has no data modification time; its system.parts has a
-- modification_time, but only for tables it has already loaded, and that time moves with every
-- merge and mutation without any data arriving (companies, loaded in September, shows a part
-- dated 2026-11-16, written by a MATERIALIZE INDEX). Only the writer's system.part_log tells an
-- insert from a rewrite, so the writer writes the answer down here.
--
-- The latest snapshot, which is what the website shows:
--
--     SELECT dataset, table, last_update, rows FROM datasets.table_stats
--     WHERE time = (SELECT max(time) FROM datasets.table_stats) ORDER BY last_update DESC
--
-- And the history of one table - when it grew, and by how much:
--
--     SELECT time, last_update, rows FROM datasets.table_stats WHERE table = 'cve' ORDER BY time
--
-- Ordered by time first, so the latest snapshot is the last granule or two and a page that
-- shows it reads next to nothing from the bucket, however long the history grows.
ATTACH TABLE datasets.table_stats UUID '8a933e69-6f6f-5842-8cff-c37527467212'
(
    time DateTime COMMENT 'When the snapshot was taken; one value for every row of a snapshot',
    dataset LowCardinality(String) COMMENT 'The directory in the repository that defines the table',
    table LowCardinality(String),
    -- The newest NewPart for the table in the writer's system.part_log: an INSERT that wrote
    -- rows, or a staging swap - REPLACE/MOVE PARTITION logs NewPart against the target. An
    -- insert of nothing writes no part and does not count. A table with no NewPart since
    -- part_log began (2026-09-30 21:32) was loaded before it; it gets its newest part's time
    -- capped at that start, which is an upper bound rather than an exact time.
    last_update DateTime COMMENT 'When rows last arrived; 0 for a table with no data',
    rows UInt64,
    bytes UInt64 COMMENT 'on disk, compressed',
    bytes_uncompressed UInt64
)
ENGINE = MergeTree
ORDER BY (time, dataset, table)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
