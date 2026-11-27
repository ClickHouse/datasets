-- Which Atlas release the tables hold, identified by the Last-Modified of proteinatlas.json.gz;
-- one row per (table, release) loaded. Tables are replaced together.
ATTACH TABLE datasets.hpa_releases UUID 'cb40915d-545f-5a06-a8b4-23504e30857d'
(
    table_name LowCardinality(String),
    released DateTime,
    source_rows UInt64,
    rows UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (table_name, released)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
