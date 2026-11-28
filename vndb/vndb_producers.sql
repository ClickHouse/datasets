-- Developers and publishers.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_producers UUID '6deeecfd-4e76-5049-81a3-5524ee0e7a00'
(
    `id` String,
    `type` LowCardinality(String),
    `lang` LowCardinality(String),
    `name` String,
    `latin` Nullable(String),
    `alias` String,
    `description` String
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
