-- And who else appears on it: the featured credit, kept apart from the main one.
ATTACH TABLE datasets.omdb_features_track UUID '50e67357-0adf-58db-877d-7fb5c7b4d622'
(
    artist_id String,
    track_id String
)
ENGINE = MergeTree
ORDER BY (artist_id, track_id)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
