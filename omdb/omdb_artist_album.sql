-- Which artist an album belongs to.
ATTACH TABLE datasets.omdb_artist_album UUID '4c280436-55c2-5186-ac46-e5daceb58603'
(
    artist_id String,
    album_id String
)
ENGINE = MergeTree
ORDER BY (artist_id, album_id)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
