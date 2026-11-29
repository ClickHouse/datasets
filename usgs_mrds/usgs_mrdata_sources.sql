-- What was downloaded for each source of usgs_mrds, and when: the ledger the monitor reconciles
-- the tables against and the update compares the source's headers with.
--
-- One row per (source, url) per load. `rows` is what the parser read out of that download, counted
-- independently of the insert, so the monitor's "the table holds what the parser read" is a real
-- check and not a table compared with itself.
ATTACH TABLE datasets.usgs_mrdata_sources UUID 'e86729fe-2ba6-51fa-b921-12d00e2aea11'
(
    source LowCardinality(String) COMMENT 'The source as it appears in usgs_mrdata_records, or mrds_csv for the usgs_mrds digest',
    url String COMMENT 'The download',
    bytes UInt64 COMMENT 'Size of the download',
    last_modified String COMMENT 'Last-Modified the server sent with it',
    etag String COMMENT 'ETag the server sent with it',
    files UInt32 COMMENT 'Table files read out of it',
    rows UInt64 COMMENT 'Rows the parser read out of it',
    loaded_at DateTime COMMENT 'When this load ran'
)
ENGINE = MergeTree
ORDER BY (source, url)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
