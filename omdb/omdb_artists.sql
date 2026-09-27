-- 5.8 million artists. The id is the YouTube channel the music is published on, so `subscribers` is
-- that channel's count at the time of the dump rather than anything a label reports.
ATTACH TABLE datasets.omdb_artists UUID '9c809e2a-4f2d-574d-8138-5a3b998bc74b'
(
    id String,                               -- a YouTube channel id, 'UC...'
    name String,
    profile_photo String,                    -- the photo token; the URL is built from it
    subscribers UInt64
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
