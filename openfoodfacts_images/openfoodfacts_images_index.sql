-- Which version of the bucket's key index each run worked from, and what it held.
--
-- The bucket publishes `data/data_keys.gz`, every object key in it, regenerated at each monthly
-- sync. The update compares its Last-Modified with this table and does nothing when it is
-- already here. The table of images is its own ledger - a run loads whatever the index lists
-- that the table does not have - so this records runs, it does not decide them.
ATTACH TABLE datasets.openfoodfacts_images_index UUID 'c2c0fbec-14d9-5cee-bff9-a3c19dd53824'
(
    last_modified DateTime COMMENT 'Of data_keys.gz',
    keys UInt64 COMMENT 'Object keys it lists',
    images UInt64 COMMENT 'Distinct (code, imgid) among them',
    units UInt32 COMMENT 'Units of work the run had',
    units_failed UInt32 COMMENT 'Units that did not load and will be retried by the next run',
    finished_at DateTime
)
ENGINE = ReplacingMergeTree(finished_at)
ORDER BY last_modified
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
