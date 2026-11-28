-- MTA datasets: the ledger of units loaded, one row per table, source and month (or weekly turnstile file), with the row count it was loaded at.
ATTACH TABLE datasets.mta_units UUID '1481bd84-22d1-5443-87d7-96b754d8b0d2'
(
    table_name LowCardinality(String),
    source_id LowCardinality(String) COMMENT 'data.ny.gov dataset id, or web.mta.info for the turnstile files',
    month Date COMMENT 'First day of the month loaded; the file week for turnstiles; 1970-01-01 for a table loaded whole',
    rows UInt64 COMMENT 'Rows loaded, equal to the count the source gave for the unit',
    source_updated_at DateTime COMMENT 'rowsUpdatedAt of the data.ny.gov dataset when the unit was loaded',
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (table_name, source_id, month)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
