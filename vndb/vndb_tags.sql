-- The visual novel tag vocabulary: content, sexual content and technical categories.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_tags UUID '95f40626-d92d-5625-910e-6a8055ff3c9a'
(
    `id` String,
    `cat` LowCardinality(String),
    `defaultspoil` Int16,
    `searchable` Bool,
    `applicable` Bool,
    `name` String,
    `alias` String,
    `description` String
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
