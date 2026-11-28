-- The character trait vocabulary.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_traits UUID 'd30eb391-69ca-53e1-b9f2-2b5d5de1ff3f'
(
    `id` String,
    `gid` Nullable(String),
    `gorder` Int16,
    `defaultspoil` Int16,
    `sexual` Bool,
    `searchable` Bool,
    `applicable` Bool,
    `name` String,
    `alias` String,
    `description` String
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
