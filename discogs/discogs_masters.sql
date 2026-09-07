-- Discogs masters: the album above its individual pressings, and where its genre and style live.
ATTACH TABLE datasets.discogs_masters UUID '3f38ab9c-b98d-5712-829f-75b9e4d536ef'
(
    id UInt32,
    main_release UInt32,                      -- the pressing Discogs treats as canonical
    title String,
    year UInt16,                              -- 0 when unknown
    artists Array(Tuple(id UInt32, name String, anv String, join_phrase String, role String)),
    genres Array(LowCardinality(String)),     -- Discogs' own taxonomy: a dozen or so genres
    styles Array(LowCardinality(String)),     -- and several hundred styles beneath them
    data_quality LowCardinality(String),
    videos UInt16
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 86400;
