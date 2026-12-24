-- The 48 people, organizations, booklets and files the Open Gauquelin Database is made of.
-- opengauquelin.org, CC BY-SA 4.0.
ATTACH TABLE datasets.gauquelin_sources UUID 'ec9d1bee-ea33-5841-aa04-34ad32893850'
(
    slug String,
    name String,
    type LowCardinality(String),
    authors Array(String),
    description String,
    parents Array(String) COMMENT 'gauquelin_sources.slug'
)
ENGINE = MergeTree
ORDER BY slug
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
