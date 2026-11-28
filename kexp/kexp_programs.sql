-- KEXP's programs: the named slots a show belongs to - Variety Mix, The Morning Show, Audioasis,
-- Expansions, Wo' Pop and the rest, about forty. Rebuilt daily from https://api.kexp.org/v2/programs/.
ATTACH TABLE datasets.kexp_programs UUID '11cefc7a-921e-5383-a15c-823a6e9dd7c9'
(
    id UInt32,
    name String,
    description String,
    tags String COMMENT 'comma-separated genre tags',
    is_active Bool,
    image_uri String,
    thumbnail_uri String,
    location UInt16,
    location_name LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
