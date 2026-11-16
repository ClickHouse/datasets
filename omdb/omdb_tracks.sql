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
    album String,                            -- omdb_albums.id

    -- Full-text search over `title`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(title, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX title_text(title) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(title)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
