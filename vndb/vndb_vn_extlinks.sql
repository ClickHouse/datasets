-- External links of visual novels.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_vn_extlinks UUID '3bcf2619-420c-5f42-a970-070e6bf191a5'
(
    `id` String,
    `link` Int32
)
ENGINE = MergeTree
ORDER BY (id, link)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
