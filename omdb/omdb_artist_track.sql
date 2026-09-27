-- Who performed a track. A track can name several artists; this is the main credit.
ATTACH TABLE datasets.omdb_artist_track UUID '1c6c4290-cd83-530f-87e5-8b0ad9616b52'
(
    artist_id String,
    track_id String
)
ENGINE = MergeTree
ORDER BY (artist_id, track_id)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
