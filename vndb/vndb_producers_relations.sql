-- Relations between producers: parent, subsidiary, imprint, former name.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_producers_relations UUID 'df906b90-4fb7-53f9-90fa-636d9c24aed8'
(
    `id` String,
    `pid` String,
    `relation` LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (id, pid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
