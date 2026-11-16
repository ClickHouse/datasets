-- Overture Maps buildings: the centroid of every building footprint on Earth (2.5 billion) with class, height and floors.
ATTACH TABLE datasets.overture_buildings UUID '75135ffb-cd9d-5307-95e0-50a34c2f7e00'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    lat Float64,
    lon Float64,
    name String,
    class LowCardinality(String),
    subtype LowCardinality(String),
    height Float32,
    num_floors Int16,
    roof_shape LowCardinality(String),

    -- Full-text search over `name`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(name, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX name_text(name) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(name)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY mortonEncode(mercator_x, mercator_y)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
