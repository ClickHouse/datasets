-- Discogs releases: one physical or digital issue each. This is the heart of Discogs and the reason
-- it exists - the catalogue number, the pressing plant, the matrix, the country, the format.
ATTACH TABLE datasets.discogs_releases UUID 'ed79b8d8-3e60-597d-b69c-5e2bb6e54b80'
(
    id UInt32,
    status LowCardinality(String),            -- Accepted, Draft or Deleted
    title String,
    country LowCardinality(String),
    released String,                          -- as entered: '1985', '1985-06' or '1985-06-17'
    -- `released` is entered by hand and comes in every partial form, including '1999-03-00' for a
    -- month with no day. Take the components that are there and default the rest to 1.
    -- OrZero throughout: ClickHouse evaluates both sides of an AND, so a guard in front of a plain
    -- toInt32 does not stop it seeing the releases whose date is '', '?' or 'Unknown'. The lower bound
    -- is 1000 rather than 1900 because Date32 reaches back to year 0 - Discogs has cylinder and disc
    -- records from 1895 on, and there is no reason to lose them.
    released_date Nullable(Date32) MATERIALIZED if(
        toInt32OrZero(substring(released, 1, 4)) BETWEEN 1000 AND 2200,
        makeDate32(toInt32OrZero(substring(released, 1, 4)),
                   greatest(toInt32OrZero(substring(released, 6, 2)), 1),
                   greatest(toInt32OrZero(substring(released, 9, 2)), 1)),
        NULL),
    notes String,
    data_quality LowCardinality(String),
    master_id UInt32,                         -- 0 for a release with no master
    is_main_release Bool,
    artists Array(Tuple(id UInt32, name String, anv String, join_phrase String, role String)),
    extraartists Array(Tuple(id UInt32, name String, anv String, join_phrase String, role String)),
    labels Array(Tuple(id UInt32, name String, catno String)),
    companies Array(Tuple(id UInt32, name String, catno String, role String)),  -- 'Pressed By', 'Recorded At'
    formats Array(Tuple(name String, qty UInt16, text String, descriptions Array(String))),
    genres Array(LowCardinality(String)),
    styles Array(LowCardinality(String)),
    identifiers Array(Tuple(type String, value String, description String)),  -- barcodes, matrix runouts
    videos UInt16,
    track_count UInt16,
    INDEX idx_master master_id TYPE minmax GRANULARITY 4,

    -- Full-text search over `notes`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(notes, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX notes_text(notes) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(notes)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
