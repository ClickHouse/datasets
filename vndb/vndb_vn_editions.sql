-- Editions that staff credits can be grouped under.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_vn_editions UUID 'e4d7fe5f-5ee4-53cf-acb0-1d9edfbb6526'
(
    `id` String,
    `lang` LowCardinality(Nullable(String)),
    `eid` Int16,
    `official` Bool,
    `name` String
)
ENGINE = MergeTree
ORDER BY (id, eid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
