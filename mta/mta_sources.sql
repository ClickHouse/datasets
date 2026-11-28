-- MTA datasets: each data.ny.gov dataset loaded in full, with its rowsUpdatedAt and row count at the time; a dataset is counted at the source again only when its rowsUpdatedAt moves.
ATTACH TABLE datasets.mta_sources UUID '87ebcb23-a9ff-5ac2-b869-5549403cc10a'
(
    table_name LowCardinality(String),
    source_id LowCardinality(String) COMMENT 'data.ny.gov dataset id',
    rows_updated_at DateTime COMMENT 'rowsUpdatedAt of the dataset when every month of it was in the ledger',
    rows UInt64 COMMENT 'Rows of the dataset then, the sum of its months in mta_units',
    recorded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(recorded_at)
ORDER BY (table_name, source_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
