-- Which character appears in which visual novel, optionally per release, and in what role.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_chars_vns UUID '8da1272a-6ccb-5599-9b9d-2f1195bfe640'
(
    `id` String,
    `vid` String,
    `rid` Nullable(String),
    `role` LowCardinality(String),
    `spoil` Int16
)
ENGINE = MergeTree
ORDER BY (id, vid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
