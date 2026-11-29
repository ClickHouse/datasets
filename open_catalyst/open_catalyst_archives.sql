-- One row per release archive of open_catalyst_frames that has been loaded completely: its size
-- when it was read, how many members and frames came out of it, and the README it carries (the
-- S2EF archives state their frame count there, which the monitor checks against).
--
-- A record, not the ledger: what is already loaded is decided from open_catalyst_frames itself (the
-- distinct `member` values of a source), so a run that dies between its last insert and this row
-- duplicates nothing - the next run finds every member present and only writes this row.
ATTACH TABLE datasets.open_catalyst_archives UUID 'e53828a4-08d2-5eb3-8d81-02deedfece84'
(
    project LowCardinality(String),
    source LowCardinality(String),
    url String,
    content_length UInt64 COMMENT 'Bytes, when it was loaded',
    last_modified String COMMENT 'Last-Modified header, when it was loaded',
    members UInt32 COMMENT 'Trajectory files (S2EF: extxyz/txt pairs) loaded from it',
    frames UInt64,
    readme String COMMENT 'The README file(s) inside the archive, verbatim, if any',
    loaded_at DateTime('UTC')
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (project, source)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
