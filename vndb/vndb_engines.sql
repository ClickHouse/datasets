-- Game engines releases are built on.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_engines UUID '9de7985a-24a4-585b-bcd8-2fbb204702d7'
(
    `id` Int32,
    `name` String,
    `description` String
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
