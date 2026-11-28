-- People credited on visual novels.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_staff UUID '0a53536f-364a-52ce-9a37-21f198c2c82f'
(
    `id` String,
    `gender` LowCardinality(String),
    `lang` LowCardinality(String),
    `main` Int32,
    `description` String,
    `prod` Nullable(String)
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
