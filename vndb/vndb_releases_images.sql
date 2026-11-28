-- Package and other images of releases.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_releases_images UUID 'f5303d11-ae37-5008-9757-b984f91f3674'
(
    `id` String,
    `img` String,
    `vid` Nullable(String),
    `itype` LowCardinality(String),
    `lang` Array(LowCardinality(String))
)
ENGINE = MergeTree
ORDER BY (id, img)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
