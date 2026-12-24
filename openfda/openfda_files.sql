-- The files behind each load of this dataset: what the source says each one has, and when it was loaded.
ATTACH TABLE datasets.openfda_files UUID '737b1066-3713-5c94-8573-f6ec485138aa'
(
    endpoint LowCardinality(String) COMMENT 'Such as drug/event',
    loaded_at DateTime COMMENT 'One value for each load of an endpoint; the newest one is in the tables',
    export_date Date COMMENT 'When FDA made the export',
    file String,
    records UInt32 COMMENT 'Number of records, from the manifest. The load fails if the file has another number'
)
ENGINE = MergeTree
ORDER BY (endpoint, loaded_at, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
