-- Which CollecTor monthly archives the tor_metrics tables were loaded from: one row per archive
-- per table per load.
--
-- CollecTor re-issues the current month's archive every day and rewrites the previous month's
-- once a few days into the next, so an archive can be loaded several times; each load adds only
-- what is new, and writes a row here with the archive's Last-Modified. An archive is pending when
-- its (archive, last_modified) has no row.
--
-- `staged` is how many rows the archive produced; `present` is how many rows the table holds
-- from it after the load. They differ for server descriptors, where a descriptor in two
-- neighbouring archives is kept once, under the first. The newest row of each (archive, tbl)
-- summed over `present` equals the table's count.
--
-- Written after the rows, and `present` is measured, not accumulated: a crash in between costs a
-- repeated load, which adds nothing, and the row it then writes is right.
ATTACH TABLE datasets.tor_archives UUID 'd0c5dfeb-ebe4-5641-8308-82b53ffec17c'
(
    type LowCardinality(String) COMMENT 'consensuses, server-descriptors or exit-lists',
    archive String COMMENT 'e.g. consensuses-2026-10.tar.xz',
    month Date COMMENT 'The month the archive is for',
    last_modified DateTime COMMENT 'Last-Modified of the archive in the CollecTor listing (minute precision), UTC',
    bytes UInt64 COMMENT 'Size of the archive downloaded',
    files UInt32 COMMENT 'Descriptor files in the archive, counted by tar',
    tbl LowCardinality(String) COMMENT 'The table loaded',
    staged UInt64 COMMENT 'Rows the archive produced',
    present UInt64 COMMENT 'Rows the table holds from this archive after the load',
    loaded_at DateTime
)
ENGINE = MergeTree
ORDER BY (type, archive, tbl, loaded_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
