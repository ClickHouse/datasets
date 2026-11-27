-- Which Logan release logan_assemblies holds. One row per version loaded; the table is replaced
-- when a newer version appears, so the newest row describes it.
ATTACH TABLE datasets.logan_versions UUID '00ff8a0d-5775-554b-90de-e94645976e25'
(
    version String COMMENT 'Logan release, e.g. 1.2',
    source_key String COMMENT 'The object in s3://logan-pub it was loaded from',
    runs UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY version
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
