-- Physical and digital media of releases, with quantity.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_releases_media UUID '6daa2310-360b-56e8-a347-fb1dade93068'
(
    `id` String,
    `medium` LowCardinality(String),
    `qty` Int16
)
ENGINE = MergeTree
ORDER BY (id, medium, qty)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
