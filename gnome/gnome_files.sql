-- The ledger of the gnome tables: one row per object of gs://gdm_materials_discovery read by the current
-- load, with the generation, size and MD5 the bucket reported. The update compares these with the bucket
-- and reloads when any differ.
ATTACH TABLE datasets.gnome_files UUID '31fa7620-876d-56f8-890c-fe570f444e05'
(
    object String COMMENT 'Object name in the bucket, e.g. gnome_data/by_id.zip',
    generation UInt64 COMMENT 'GCS generation number; changes whenever the object is replaced',
    size UInt64 COMMENT 'Bytes',
    md5 String COMMENT 'Base64 MD5 from the bucket metadata',
    updated DateTime COMMENT 'When the object was last written (UTC)',
    target LowCardinality(String) COMMENT 'The table the object was loaded into',
    rows UInt64 COMMENT 'Records the object contributed (CSV rows, or CIF files)',
    loaded_at DateTime COMMENT 'When it was loaded'
)
ENGINE = MergeTree
ORDER BY object
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
