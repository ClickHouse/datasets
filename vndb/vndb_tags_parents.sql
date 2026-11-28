-- The tag tree.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_tags_parents UUID '75de6fc9-596c-5fb9-8fd0-000dd347776b'
(
    `id` String,
    `parent` String,
    `main` Bool
)
ENGINE = MergeTree
ORDER BY (id, parent)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
