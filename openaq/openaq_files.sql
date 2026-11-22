-- The load ledger: one row per archive file loaded into openaq_measurements, with the
-- Last-Modified it had when it was listed. A file is pending when the archive lists it with a
-- (path, file_time) pair that is not here - which covers new files and the ones OpenAQ patches
-- retroactively alike.
--
-- Written after the rows have landed. A run that dies in between leaves files loaded and not
-- recorded, and the next run loads them again; openaq_measurements is a ReplacingMergeTree on the
-- natural key, so that costs a reload and not a duplicate.
ATTACH TABLE datasets.openaq_files UUID 'eef7d4ea-3a3f-524a-83af-d4a46673d284'
(
    location_id UInt32,
    path String COMMENT 'Key in s3://openaq-data-archive, e.g. records/csv.gz/locationid=2178/year=2022/month=05/location-2178-20220503.csv.gz',
    file_time DateTime COMMENT 'Last-Modified of the object when it was listed',
    size UInt32 COMMENT 'Compressed bytes',
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (location_id, path, file_time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
