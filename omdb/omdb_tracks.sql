-- Every song OMDB knows of: 154 million of them, each with its title, album, runtime and how many
-- times it has been played on YouTube, which is where the database is assembled from.
--
-- The dump carries seven more columns than this table does - titletrgm, albumtrgm, artiststrgm and
-- four tsvectors. They are PostgreSQL's own search indexes, rebuilt from the titles either side of
-- them, and they are five sixths of the 60 GB the table takes in the dump. ClickHouse has its own
-- way of searching text, so they are dropped rather than carried.
ATTACH TABLE datasets.omdb_tracks UUID '3efbe903-d692-5810-ac84-157ac1cb95b3'
(
    id String,                               -- the track's own id
    playback_clean String,                   -- omdb_playbacks.id of the clean version, if there is one
    playback_explicit String,                -- and of the explicit version
    mxid String,                             -- the MusicBrainz-style external id, where one is known
    title String,
    runtime_seconds UInt32,
    views UInt64,                            -- YouTube plays at the time the dump was taken
    album_index UInt32,                      -- the track's position on its album, 1-based
    album String                             -- omdb_albums.id
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
