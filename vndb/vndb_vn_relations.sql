-- Relations between visual novels: sequel, prequel, fandisc, shared setting and so on.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_vn_relations UUID '2c9b3656-eb66-5a0c-a743-1f3cc1c1955e'
(
    `id` String,
    `vid` String,
    `relation` LowCardinality(String),
    `official` Bool
)
ENGINE = MergeTree
ORDER BY (id, vid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
