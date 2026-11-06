-- The seven competitions in the release.
ATTACH TABLE datasets.soccer_competitions UUID 'a4f56338-c441-544d-a59b-16c6edc101b3'
(
    competition_id UInt32,
    name String,
    area_name LowCardinality(String),
    format LowCardinality(String),
    type LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (competition_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
