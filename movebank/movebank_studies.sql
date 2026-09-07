-- One row per published data package: what it is, who made it, and under which licence.
ATTACH TABLE datasets.movebank_studies UUID '26bac65c-75a6-53dd-9596-4b6cad38c449'
(
    study_id LowCardinality(String),
    title String,
    doi String,
    handle String,
    license LowCardinality(String),
    license_uri String,
    authors Array(String),
    subjects Array(String),
    issued Date,
    files Array(String),
    events UInt64
)
ENGINE = MergeTree
ORDER BY study_id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 86400;
