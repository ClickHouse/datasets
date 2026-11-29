-- Where the raw measurement behind a row of ooni_fastpath lives: the object in OONI's public bucket
-- s3://ooni-data-eu-fra/ and the line of it, as OONI's own index (its `jsonl` table) records.
-- The raw measurement is the full JSON the probe uploaded - every DNS answer, TCP connect, TLS
-- handshake and HTTP response - which this collection does not copy (tens of terabytes compressed).
-- With this table ClickHouse can read one straight from OONI's bucket; see the queries.
-- CC BY-NC-SA 4.0: see LICENSE-ooni.md.
--
-- OONI exported it at the same time as fastpath, so it covers the same span and stops in 2025.
-- For a later measurement, api.ooni.io/api/v1/raw_measurement?measurement_uid=... returns the body.
--
-- **For 2020-10 to 2021-11 OONI's index has no measurement_uid**: those entries are empty in that
-- column and identify the measurement by (report_id, input) instead - join on that pair for those
-- months. Every column is in the sort key so that only identical rows collapse; keyed on
-- measurement_uid alone, the first load folded every one of those entries into a single row.
ATTACH TABLE datasets.ooni_raw_index UUID 'cdb9791e-2c53-5914-ae41-719a311d5dae'
(
    measurement_uid String COMMENT 'Empty for entries from 2020-10 to 2021-11; use report_id and input for those',
    report_id String,
    input String,
    s3path String COMMENT 'Key in s3://ooni-data-eu-fra: raw/<day>/<hour>/<cc>/<test>/*.jsonl.gz since 2020-10, jsonl/<test>/<cc>/<day>/... for the reprocessed history',
    linenum UInt32 COMMENT 'Line of the gzipped JSON Lines file holding the measurement, counting from 0',
    date Nullable(Date) COMMENT 'As OONI recorded it; NULL where its index has 1970-01-01',
    source String COMMENT 'For reprocessed history, the original canned/ or autoclaved/ object the measurement came from'
)
ENGINE = ReplacingMergeTree
ORDER BY (measurement_uid, report_id, input, s3path, linenum)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
