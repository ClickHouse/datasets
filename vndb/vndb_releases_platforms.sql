-- Platforms of releases.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_releases_platforms UUID '3accf9ce-2e52-5839-90ad-d4531f60ea97'
(
    `id` String,
    `platform` LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (id, platform)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
