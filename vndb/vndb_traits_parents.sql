-- The trait tree.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_traits_parents UUID '8ab83847-bd87-58c0-813d-892d5e096f5f'
(
    `id` String,
    `parent` String,
    `main` Bool
)
ENGINE = MergeTree
ORDER BY (id, parent)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
