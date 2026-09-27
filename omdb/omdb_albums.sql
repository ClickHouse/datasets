-- 28 million albums, singles and compilations.
ATTACH TABLE datasets.omdb_albums UUID 'ce5133ef-0586-597a-a982-4b0ae665132f'
(
    id String,
    title String,
    artwork String,                          -- the artwork token; the URL is built from it
    type String,                             -- 'album', 'single', 'compilation', ...
    year UInt16                              -- 0 where the dump has none
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
