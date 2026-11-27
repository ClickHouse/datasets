-- Which provider files alphafold_models was loaded from. One row per (file, Last-Modified) loaded;
-- the update reloads the table when any file changes, and the newest rows describe what is in it.
ATTACH TABLE datasets.alphafold_snapshots UUID '55858037-8025-5faa-9ad2-deb93d760ea0'
(
    file String COMMENT 'File name under release/metadata/, e.g. gdm_2025_09.csv',
    modified DateTime,
    bytes UInt64,
    models UInt64 COMMENT 'Rows loaded from this file',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (file, modified)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
