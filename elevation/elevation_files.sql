-- One row per source tile loaded, which is how a 189 GiB download resumes.
--
-- The ledger behind [elevation_tiles](../elevation/). 65,341 one-degree tiles go in; each
-- contributes exactly thirty-six rows, and this says which have been done, how big the source
-- was and what came out of it.
--
--     SELECT count(), formatReadableSize(sum(bytes)) FROM datasets.elevation_files
--
-- The unit of work is a latitude band, not a tile: 'N44' is 361 tiles and one insert. A band is
-- recorded here tile by tile all the same, so a band that fails half way can be told from one
-- that was never started.
ATTACH TABLE datasets.elevation_files UUID '38acf3ef-bd6f-5d31-9379-605e4c64b3c0'
(
    band LowCardinality(String) COMMENT 'The latitude band, N44 or S09',
    tile LowCardinality(String),
    bytes UInt64 COMMENT 'The gzipped .hgt as published',
    rows_loaded UInt32 COMMENT 'Always 36 for a tile that loaded completely',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (band, tile)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
