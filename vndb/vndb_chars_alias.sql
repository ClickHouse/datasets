-- Alternative names of characters.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_chars_alias UUID '825165ac-993d-517c-b76a-cb7c0998b54c'
(
    `id` String,
    `spoil` Int16,
    `name` String,
    `latin` Nullable(String)
)
ENGINE = MergeTree
ORDER BY (id, name)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
