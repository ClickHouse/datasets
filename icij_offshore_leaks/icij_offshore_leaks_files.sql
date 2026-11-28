-- Which ICIJ export each build read: one row per CSV per build, with the number of records in it
-- as counted on its own, apart from the transform that loads it. The newest build's node files
-- sum to icij_offshore_leaks_nodes and its relationships.csv row is
-- icij_offshore_leaks_relationships. Written after both tables are swapped in, so a crash costs
-- a repeated build, never a double count.
ATTACH TABLE datasets.icij_offshore_leaks_files UUID '23a40e49-cede-542d-96a7-3d5455a637ff'
(
    file_name LowCardinality(String),
    rows UInt64,
    generated_on Date COMMENT 'From the GENERATED_ON_<date>.txt marker in the zip',
    last_modified DateTime('UTC') COMMENT 'Last-Modified of full-oldb.LATEST.zip',
    etag String,
    zip_bytes UInt64,
    loaded_at DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY (loaded_at, file_name)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
