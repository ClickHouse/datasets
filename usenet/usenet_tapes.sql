-- The load ledger: one row per tape directory in the archive.
--
-- The archive is organised as 141 tapes plus a `Scavenged` tree of material recovered from the
-- ones that had degraded. A tape is the unit recorded here, with the number of article files
-- found in it and the number that reached the table, so the monitor has two independent counts.
--
-- `undated` and `no_message_id` are recorded because they are properties of a 1980s corpus
-- rather than faults: a tape where they suddenly went to zero, or to everything, would mean the
-- parse had changed.
ATTACH TABLE datasets.usenet_tapes UUID '78fcaf6d-bf57-585d-969f-e61a28c100d9'
(
    tape LowCardinality(String),
    articles UInt64,                            -- article files found on this tape
    rows_loaded UInt64,
    undated UInt64,                             -- Date header missing or unparseable
    no_message_id UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
-- No PARTITION BY. ~142 rows.
ORDER BY tape
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
